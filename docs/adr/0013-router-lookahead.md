# 0013. Opcjonalny router z lookahead (wariant V3)

- Status: Zaakceptowana
- Data: 2026-12-10

## Kontekst

Zachłanny router z [ADR 0007](0007-chromosom-router.md) przesuwa kubit `a` bramki `(a, b)` wzdłuż najkrótszej ścieżki
(najniższy indeks następnego kroku) i nie patrzy na kolejne bramki. Po wersjach V0–V2 jakość względem SABRE nie
zmieniła się mimo 8–12× większej przepustowości: nasze wyniki są gorsze od SABRE około 1,2–1,7× dla QAOA i 2,8–4,7×
dla QFT, więc ograniczenie jest algorytmiczne (router), a nie wydajnościowe. Router wykonuje bramki w stałej
kolejności obwodu, a wybór kroku jest ustalony z góry.

Ograniczenia: ta sama procedura ma działać na hoście i na GPU (`QMAP_HD`, bez STL i alokacji), fitness musi być
funkcją samego chromosomu, a wyniki V0–V2 (kampanie, cele TTT) muszą pozostać powtarzalne.

## Rozważane opcje

- (a) Router w stylu SABRE: warstwa frontowa, zmiennoprzecinkowy współczynnik `decay`, wykonywanie bramek poza kolejnością.
- (b) Router zachłanny z lookahead: ta sama kolejność bramek i ten sam zasięg ruchu, ale wybór SWAP spośród
  kandydatów na najkrótszej ścieżce według ważonej odległości `k` kolejnych bramek.
- (c) Zastąpienie routera zachłannego nowym bez przełącznika.

## Decyzja

Wybieramy (b) jako wariant V3, włączany opcją `--lookahead K` (liczba całkowita `K >= 0`, domyślnie `0`).
`K = 0` oznacza router zachłanny, czyli zachowanie V1/V2 bez zmian.

`route_lookahead` (`cpp/include/qmap/router.hpp`): dla bramki `g = (a, b)`, dopóki `d = dist[pa][pb] > 1`:

1. Kandydaci w stałej kolejności: (A) ruchy `a` – każde fizyczne `w = 0..n_phys-1` rosnąco z `dist[pa][w] = 1`
   i `dist[w][pb] = d-1`; potem (B) ruchy `b` – każde `w` rosnąco z `dist[pb][w] = 1` i `dist[pa][w] = d-1`.
   Kandydat to SWAP fizycznych kubitów `(p, w)`, gdzie `p = pa` (A) lub `p = pb` (B).
2. Wynik kandydata: suma po `j = 1..k` (dopóki `g+j < n_pairs`) z `(k-j+1) * dist[pos'(x)][pos'(y)]` dla bramki
   `g+j = (x, y)`, gdzie `pos'` to położenie kubitu po hipotetycznym SWAP. Tylko liczby całkowite (`int`).
3. Wygrywa kandydat o ściśle najmniejszym wyniku, przy remisie pierwszy w kolejności. SWAP wykonuje wspólna funkcja
   `swap_physical`, tak samo jak router zachłanny.

Każdy SWAP zmniejsza `dist[pa][pb]` dokładnie o 1, więc pętla kończy się po `d-1` krokach, a wynik jest poprawny
(bramka wykonuje się na sąsiadujących kubitach), tak jak w routerze zachłannym. Przy `k = 0` wszystkie wyniki są 0,
a pierwszy kandydat (A) to sąsiad o najniższym indeksie na najkrótszej ścieżce, czyli `next_hop`: `route_lookahead(k=0)`
jest tożsame z `route()` co do bitu (test regresji). Wybór między `route()` a `route_lookahead()` robi `route_k`; ta sama
wartość `k` trafia do jądra GPU (`GpuFitness`), do emisji obwodu (`route_circuit`, `--out-qasm`, układ końcowy
i walidacja) oraz do `summary.json` (`"lookahead": K`).

Złożoność: dla jednej bramki co najwyżej `D-1` SWAP (`D` – średnica grafu, 12 dla Falcon 27); każdy SWAP przegląda
`n_phys` kandydatów i ocenia co najwyżej `2Δ` z nich (`Δ` – maksymalny stopień) po `k` bramkach. Razem
`O(G · D · (n_phys + Δ · k))` czasu i `O(1)` dodatkowej pamięci na osobnika. Układ pamięci współdzielonej jądra
nie zmienia się.

## Argumenty za i przeciw

### (a) Router w stylu SABRE (warstwa frontowa, `decay`, wykonanie poza kolejnością)
- Za: najbliższy temu, co robi baseline; wykonanie poza kolejnością może usunąć część przewagi SABRE na QFT.
- Przeciw: stan na wątek (warstwa frontowa, liczniki zależności, `decay`) to około 22 KB pamięci współdzielonej
  przy bloku 256 wątków, czyli poza budżetem 48 KiB razem z tabelami; ryzyko zapętleń i potrzeba „zaworu”
  bezpieczeństwa; rozbieżność hosta i urządzenia przy remisach w `float`; trudniejsza analiza złożoności.

### (b) Router zachłanny z lookahead
- Za: ten sam szkielet, kolejność bramek i gwarancja zakończenia; arytmetyka całkowita, więc host i GPU zgadzają
  się co do bitu; `O(1)` pamięci na osobnika; `k = 0` odtwarza V2, więc istniejące wyniki pozostają porównywalne.
- Przeciw: wciąż w kolejności obwodu, więc nie zmniejszy luki wynikającej z wykonywania poza kolejnością;
  koszt oceny rośnie z `k`.

### (c) Zastąpienie routera zachłannego
- Za: jeden router, mniej kodu.
- Przeciw: zmienia funkcję celu, więc łamie powtarzalność kampanii V0–V2 i cele TTT (zob. [ADR 0010](0010-ttt.md)).

## Konsekwencje

- Pozytywne: wybór kroku uwzględnia kolejne bramki; domyślne zachowanie (`--lookahead 0`) bez zmian; wynik
  walidowany tym samym potokiem (`validate.py`) co dotychczas.
- Do zmierzenia: spadek `evals/s` dla `k` w {0, 4, 8, 16}. Jakość mierzymy istniejącym protokołem jakości (120 s,
  4 instancje × 10 ziaren) względem SABRE. Przyspieszenie porównujemy tylko w obrębie jednego wariantu.
- Cele TTT routera zachłannego nie są porównywalne z V3; nowy pilot wykonujemy tylko wtedy, gdy V3 wejdzie do
  badania skalowania.
- Hipoteza: lookahead poprawi bardziej QAOA niż QFT, bo luka na QFT wynika głównie z wykonywania bramek poza
  kolejnością, którego V3 nie zmienia.
- Ryzyko: jeśli zysk jakości nie rekompensuje spadku `evals/s`, V3 pozostaje opcją i nie jest domyślny.

## Aktualizacja 2026-12-13

Smoke test V3 (5 generacji, ziarno 1, RTX 5080, populacja 16384, `results/m4/smoke/AMG-NORTH/sweep.csv`): na qft_n27
router zachłanny daje 1751 SWAP-ów, `K = 2` 359, `K = 4` 358, `K = 8` 452, `K = 16` 503 (SABRE min 341; zachłanny GA po
120 s na 3 węzłach 1594); qft_n12 `K = 4`: 64 (SABRE 51, zachłanny GA 150); qaoa_n8 `K = 4`: 8 (SABRE 6).
Hipoteza z sekcji „Konsekwencje” („lookahead poprawi bardziej QAOA niż QFT”) wygląda więc na obaloną dla QFT: zysk jest
tam wielokrotny. Prawdopodobny mechanizm: kolejne bramki QFT dzielą kubit kontrolny, więc przesuwanie drugiego końca
zostawia go na miejscu. Głębsze okna (`K = 8, 16`) są gorsze: liniowe wagi na długim oknie rozmywają sygnał. Wynik jest
wstępny (5 generacji); rozstrzygnie go kampania 120 s dla `K` w {0, 2, 4} ([badania-m4.md](../badania-m4.md), sekcja 3.5).
