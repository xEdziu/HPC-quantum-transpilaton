# Badania (milestone 4) – materiał do sprawozdania

Ten dokument jest paczką materiałów źródłowych do sprawozdania z milestone'u 4 („Badania”): wykresy z propozycjami
podpisów, gotowe do przeniesienia tabele, podsumowanie złożoności (RAM/PRAM) oraz lista zastrzeżeń, które trzeba
zapisać w tekście. To nie jest proza sprawozdania. Układ jest taki sam jak w
[wyniki-v2-dla-sprawozdania.md](wyniki-v2-dla-sprawozdania.md):

- najważniejsze w kilku zdaniach, cel, metodyka i konfiguracja;
- lista wykresów z podpisami i priorytetami (co wstawić na pewno);
- tabele wyników (rozmiar problemu, populacja, wątki, skalowanie 1 -> 3 węzły, jakość, pamięć i sieć, V3.0 vs V3.1);
- złożoność w RAM/PRAM z kontrolą empiryczną;
- zastrzeżenia (zagrożenia trafności);
- odtwarzalność (polecenia, commity).

Źródło prawdy: [badania-m4.md](badania-m4.md) (sekcje 1–6; sekcja 6 – wyniki, 4 – złożoność, 5 – iteracja V3.0 -> V3.1).
Wszystkie liczby poniżej sprawdzono z plikami CSV w `results/` (lista rozbieżności na końcu, sekcja „Kontrola liczb”).
Decyzje projektowe: [dziennik-decyzji.md](dziennik-decyzji.md).

## Najważniejsze w ośmiu zdaniach

1. **Rozmiar problemu.** Czas oceny populacji rośnie liniowo z liczbą bramek `cx` dla `K >= 8` (nachylenie log-log
   0,98–1,06 dla QFT i 1,00–1,23 dla QAOA); dla `K = 0` nachylenie to tylko 0,27–0,73, bo o czasie decyduje stały
   narzut uruchomienia kernela i kopii.
2. **Lookahead.** Koszt oceny względem `K = 0` jest bliski `1 + K` (qft_n27, RTX 5080: 3,2 / 5,0 / 8,7 / 16,9 dla
   `K` = 2 / 4 / 8 / 16), zgodnie z członem `(1 + k)` w złożoności `O(G·D·Δ·(1+k))`.
3. **Populacja.** Przepustowość nasyca się przy `P` ok. 262 144 (RTX 5080 `K = 0`: 67,8 M ocen/s); moc kart to
   1 : 0,45 : 0,27 (5080 : 5070 Laptop : 3060). Przy `K = 0` wąskim gardłem jest CPU hosta, przy `K = 4` ocena.
4. **Wątki OpenMP.** Efektywność ok. 1,0 do 4 wątków, spada do 0,55 (9950X3D, 32 wątki), 0,66 (i5-10400, 12 wątków)
   i 0,31 (i7-14650HX, 24 wątki). Nadsubskrypcja (16 wątków na 12) obniża przyspieszenie z 7,88 do 5,64.
5. **Skalowanie 1 -> 3 węzły.** Cały system skraca medianę TTT 2,67× (średnia geometryczna po 11 komórkach), efektywność
   względem zmierzonej mocy 1,61, względem liczby węzłów 0,89; jako jedyna konfiguracja nie jest nigdzie wolniejsza od
   samej RTX 5080. Moc 3 kart to tylko ok. 1,65× mocy 5080.
   **Typ karty a populacja:** w kampanii kontrolnej z równą populacją `P = 65 536` TTT skaluje się z mocą karty prawie
   dokładnie (E ≈ 1,00; sekcja 3.1); wcześniejsze anomalie (laptop bijący 5080, S 0,52 / 0,33 wobec mocy 0,43 / 0,26)
   wynikały z różnych populacji, nie z typu GPU.
6. **Jakość V3.** Lookahead zamyka lukę do SABRE: `qft_n20` 3,91× -> 1,01× (171 vs 170 SWAP-ów), `qft_n12` 2,94× -> 1,06×;
   zalecane `K = 4`. Żaden z 120 przebiegów nie dał mniej SWAP-ów niż SABRE-min.
7. **Pamięć i sieć nie są ograniczeniem.** VRAM zgadza się ze wzorem co do bajta (8,13 MB dla `P = 262 144`), RSS to
   62 B na osobnika + ok. 122–135 MB, migracja to ok. 12–16 B/s na rank 0 (ułamek 10⁻⁷ łącza 1 Gbps).
8. **Równa populacja (kontrola).** 5070L i 3060 względem 5080 przy `P = 65 536`: średnia geometryczna S 0,472 / 0,268,
   E 1,003 / 1,006 (przepustowość 0,471 / 0,261 mocy 5080). Większa populacja nie jest lepsza na jednostkę czasu dla tych
   celów (5080: mediana TTT z `P = 65 536` ok. 9 % krótsza niż z 262 144).

## 1. Cel, metodyka i konfiguracja (sekcje 1–3 sprawozdania)

**Cel.** Zbadać, jak czas i zasoby (pamięć, sieć) zależą od rozmiaru problemu, głębokości lookahead i liczby oraz typu
jednostek obliczeniowych; zmierzyć skalowanie od 1 węzła do całego systemu (przyspieszenie, efektywność); porównać
złożoność teoretyczną (RAM/PRAM) z pomiarem; pokazać, że wyniki da się odtworzyć.

**Badania (z [badania-m4.md](badania-m4.md), sekcja 1).**

| Nr | Badanie | Pytanie |
|----|---------|---------|
| B1 | Rozmiar problemu i głębokość lookahead | jak czas oceny/generacji rośnie z liczbą bramek `cx` i z `K` |
| B2 | Populacja | gdzie przepustowość GPU się nasyca; ile RAM i VRAM zajmuje populacja |
| B3 | Wątki OpenMP | przyspieszenie i efektywność części CPU generacji (`ops_time_s`) |
| B4 | Pamięć i sieć w przebiegach TTT | `peak_rss_bytes`, `gpu_alloc_bytes`, bajty migrantów na sekundę |
| B5 | Skalowanie 1 węzeł -> system | TTT, przepustowość, S i E dla 1 / 2 / 3 kart oraz kart osobno |
| B6 | Jakość z lookahead (V3) | czy `K > 0` poprawia liczbę SWAP-ów w stałym czasie 120 s |

**Metodyka (skrót; pełna: badania-m4.md, sekcja 2).**

- Przemiatania B1–B3: osobny proces `qmap_ga` na krok (jedna wyspa), `--generations 30`, 3 powtórzenia, ziarno = numer
  powtórzenia; generacja 0 odrzucona (rozgrzewka CUDA); rozgrzewka przed pomiarem; `nvidia-smi` co 500 ms.
- Populacja fazy `size` = 65 536 (przy 16 384 o czasie decydował narzut uruchomienia, nie praca kernela).
- Reguła TDR: krok z oceną > 1,0 s powoduje pominięcie większych `K`/`P` (nie zadziałała nigdy; maks. 0,178 s).
- Przemiatanie wątków: przyspieszenie liczone względem 1 wątku na `ops_time_s`; wynik algorytmu nie zależy od liczby wątków.
- Kontrola równej populacji (sekcja 3.1): te same cele i protokół, `P = 65 536` na wszystkich kartach, jeden węzeł na konfigurację.
- TTT (B5): 10 powtórzeń, limit 120 s, progi `T_ε = ⌈(1+ε)·B⌉`, ε = 0,10 / 0,05 / 0,02 (z pilotażu V0), 4 instancje.
  Mediana cenzurowana (przebieg bez sukcesu = +∞; przy 5/10 sukcesach mediana to największy z udanych czasów, przy < 5
  jest nieokreślona).
- Przyspieszenie `S` = mediana TTT {5080} / mediana TTT konfiguracji; efektywność `E` = `S` / (przepustowość konfiguracji /
  przepustowość {5080}), czyli względem **zmierzonej mocy** (Alba), a nie liczby węzłów. Dodatkowo podajemy
  `S / liczba węzłów`.
- Jakość (B6): 3 węzły, `K` w {0, 2, 4}, 4 instancje × 10 ziaren × 120 s, `--target -1` (przebieg do końca limitu).
- Walidacja: wszystkie przebiegi (240 TTT, 120 jakości, 120 kontroli równej populacji) przeszły CheckMap, test strukturalny i wektor stanu (`valid`).
- Liczba bramek `cx`: qaoa 24, 36, 48, 60, 72, 78 (n = 8…26); qft 56, 132, 240, 380, 552, 702 (n = 8…27).

### Tabela 1 – środowisko (z `node.json`)

| Host | CPU (rdzenie / wątki) | RAM | GPU (VRAM) | PCIe | Sterownik | Populacja w TTT |
|------|-----------------------|-----|------------|------|-----------|-----------------|
| AMG-NORTH (rank 0) | Ryzen 9 9950X3D (16 / 32) | 31,1 GB | RTX 5080 (16 GB; limit mocy 360 W) | gen5 x16 | 621.24 | 262 144 |
| PS04 | i5-10400 (6 / 12) | 31,9 GB | RTX 3060 (12 GB; 170 W) | max gen3 x16 | 617.14 | 131 072 |
| HYPERX_ZUBER (laptop) | i7-14650HX (16 / 24; rdzenie P+E) | 15,6 GB | RTX 5070 Laptop (8 GB) | gen5, łącze x8 | 621.47 | 65 536 |

Wspólne: Windows 11 Pro build 26300, CUDA 12.9 (nvcc 12.9.86), sieć 1 Gbps (AMG-NORTH przez wirtualną kartę Hyper-V).
Zegary w trakcie przemiatania (`nvsmi.csv`, próbki z użyciem GPU >= 50 %): RTX 5080 2647–2662 MHz, średnio 100 W; RTX 3060
do 1972 MHz, 83 W; RTX 5070 Laptop 1087–2767 MHz, 57 W, ograniczenie `0x4` (SW power cap) w 34 z 67 próbek aktywnych.

**Kolejność danych.** Wersje kodu: V3.0 (`41b4681`, `results/m4/v3.0/COMMIT.txt`) -> V3.1 (`4051293`,
`results/m4/v3.1/COMMIT.txt`, lista sąsiadów w routerze lookahead) -> noc 2026-12-13/14 na `main`, commit `d1f8a10`
(V3.1, `results/m4/night.log`). `K = 0` jest bit w bit równoważne V2.

## 2. Wykresy: lista, podpisy, priorytety

### 2.1 Rekomendowany wybór (sprawozdanie nie pomieści ok. 40 rysunków)

**Obowiązkowe (9 rysunków):**

| Nr | Plik | Wymaganie M4, które pokrywa |
|----|------|-----------------------------|
| W1 | `results/plots-m4/size_eval_time.png` | wpływ rozmiaru problemu i typu karty na czas |
| W2 | `results/plots-m4/lookahead_cost.png` | wpływ głębokości lookahead; zgodność z `(1 + k)` |
| W3 | `results/plots-m4/pop_throughput.png` | wpływ populacji i typu karty; nasycenie |
| W4 | `results/plots-m4/threads_speedup.png` | liczba jednostek (wątki): przyspieszenie i efektywność |
| W5 | `results/m4/plots-v2/ttt_ecdf_qft_n20_eps0.05.png` | skalowanie 1 -> 3 węzły (rozkład TTT) |
| W6 | `results/m4/plots-v2/ttt_ecdf_qaoa_n16_eps0.05.png` | j.w. (druga rodzina instancji) |
| W7 | `results/plots-m4/pop_memory.png` | pamięć (VRAM, RSS) i weryfikacja wzoru |
| W8 | `results/m4/v3.0/plots/size_eval_time.png` obok `results/m4/v3.1/plots/size_eval_time.png` (lub `lookahead_cost.png`) | iteracja V3.0 -> V3.1 (przed/po) |
| W9 | `results/m4/plots-eqpop/ttt_ecdf_qft_n20_eps0.05.png` | typ jednostek: karty przy równej populacji (rozdzielenie typu GPU od populacji) |

**Opcjonalne (po jednym, jeśli starczy miejsca):** `size_gen_time.png` (udział operatorów CPU w generacji),
`nvsmi_AMG-NORTH.png` (zegary, moc, temperatura), `ttt_ecdf_qft_n12_eps0.05.png`, `ttt_ecdf_qaoa_n24_eps0.05.png`
(komórka zaszumiona z kontrprzykładem), wykresy `v3.0/plots` i `v3.1/plots` dla `lookahead_cost.png` i `pop_throughput.png`.

**Pomijamy** (zachowujemy w archiwum): pozostałe ECDF dla ε = 0,10 i 0,02 (ε = 0,10 trywialne, 0,02 prawie wszędzie
cenzurowane), `nvsmi_PS04.png`, `nvsmi_HYPERX_ZUBER.png` (jedno zdanie w tekście wystarczy), wykresy `v3.0/plots` poza
parą przed/po. Dla iteracji V3.0 -> V3.1 najlepiej pokazać **tabelę ncu** (tabela 9) zamiast wykresu, bo nie ma gotowego
PNG z ncu dla V3.

### 2.2 Wykresy przemiatań (3 hosty, noc 2026-12-13/14, V3.1)

**`results/plots-m4/size_eval_time.png`** (W1)
- Podpis: „Średni czas oceny populacji (kopie + kernel) w zależności od liczby bramek `cx` dla `K` = 0, 2, 4, 8, 16
  (skala log-log), populacja 65 536, 30 generacji, średnia z 3 powtórzeń, trzy karty.”
- Pokazuje: czas oceny jako funkcję `G` i `K` na RTX 5080, RTX 5070 Laptop i RTX 3060.
- Wnioski: (1) dla `K = 8` nachylenie ok. 1,0 (praca liniowa w `G`); dla `K = 0` tylko 0,27–0,73, bo dominuje stały
  narzut; (2) kolejność kart jest taka sama przy każdym `K` (stosunek czasów 1 : 1,8 : 3,0 dla `K >= 2`).

**`results/plots-m4/lookahead_cost.png`** (W2)
- Podpis: „Koszt oceny z lookahead względem `K = 0` w zależności od głębokości `K`. Dla instancji QFT koszt jest bliski
  `1 + K` (linia odniesienia), dla krótkich obwodów QAOA mniejszy, bo stały narzut `K = 0` przykrywa część kosztu.”
- Wnioski: (1) `qft_n27`, RTX 5080: 3,2 / 5,0 / 8,7 / 16,9 wobec 3 / 5 / 9 / 17; (2) `qaoa_n26`: 2,6 / 3,6 / 5,9 / 9,8
  (do 14,9 na 3060 przy `K = 16`).

**`results/plots-m4/size_gen_time.png`** (opcjonalny)
- Podpis: „Średni czas całej generacji (operatory CPU + ocena GPU) w zależności od liczby bramek `cx` i `K`.”
- Wnioski: (1) `qft_n27`, `K = 0`: generacja 1,77 / 3,37 / 5,87 ms (5080 / 5070L / 3060), operatory CPU to większość;
  (2) dla `K >= 4` dominuje ocena (np. `K = 16`: 21,2 / 40,4 / 65,6 ms).

**`results/plots-m4/pop_throughput.png`** (W3)
- Podpis: „Przepustowość oceny [M ocen/s] w zależności od rozmiaru populacji `P` (4096…4 194 304) dla `K = 0` i `K = 4`,
  `qft_n12`, trzy karty. Przepustowość nasyca się przy `P` ok. 262 144–1 048 576, potem maleje (rosną koszty operatorów
  CPU).”
- Wnioski: (1) maksima `K = 0`: 67,8 / 30,4 / 18,2 M ocen/s (5080 / 5070L / 3060), czyli 1 : 0,45 : 0,27; (2) przy
  `P = 4 194 304` przepustowość spada o 11–32 % względem szczytu.

**`results/plots-m4/pop_memory.png`** (W7)
- Podpis: „Pamięć w zależności od rozmiaru populacji: VRAM (`gpu_alloc_bytes`, zgodna ze wzorem co do bajta) i RSS hosta
  (62 B na osobnika + stała 122–135 MB).”
- Wnioski: (1) `P = 4 194 304`: VRAM 130,0 MB, RSS 382–395 MB; (2) pamięć nie ogranicza pracy dla badanych `P` i `G`.

**`results/plots-m4/threads_speedup.png`** (W4; dane: `threads_speedup.csv`)
- Podpis: „Przyspieszenie i efektywność operatorów CPU generacji w zależności od liczby wątków OpenMP (`qft_n12`,
  `P = 262 144`, `K = 0`, 3 powtórzenia), trzy procesory.”
- Wnioski: (1) 9950X3D: S = 17,45 przy 32 wątkach (E = 0,55); (2) i5-10400: 16 wątków na 12 logicznych obniża S z 7,88
  do 5,64 (nadsubskrypcja); laptop ma najgorszą efektywność już przy 2–4 wątkach (0,88 / 0,74).

**`results/plots-m4/nvsmi_AMG-NORTH.png`, `nvsmi_PS04.png`, `nvsmi_HYPERX_ZUBER.png`** (opcjonalne)
- Podpis: „Zegar SM, moc, temperatura i użycie GPU podczas przemiatania, z zaznaczonymi fazami `size`, `pop`, `threads`.”
- Wnioski: (1) laptop ma niestały zegar (1087–2767 MHz) i ograniczenie mocy; (2) RTX 5080 pracuje przy ok. 100 W.

### 2.3 ECDF TTT, skalowanie 1 -> 3 węzły (B5)

Pliki: `results/m4/plots-v2/ttt_ecdf_<instancja>_eps<ε>.png`, 12 sztuk (4 instancje × 3 progi), każdy z 6 konfiguracjami.

**`ttt_ecdf_qft_n20_eps0.05.png`** (W5)
- Podpis: „Empiryczna dystrybuanta czasu do osiągnięcia celu (qft_n20, cel 687 SWAP-ów, ε = 0,05, 10 przebiegów na krzywą):
  1 karta (RTX 5080), 2 karty i 3 karty. Krzywe, które nie dochodzą do 1, oznaczają przebiegi bez sukcesu w 120 s.”
- Wnioski: (1) mediana 12,9 s (1 węzeł, 9/10) -> 3,01 s (5080+5070L, 10/10); 3 węzły 10,0 s (7/10); (2) konfiguracja
  z 3 kartami ma tu mniej sukcesów niż 2-węzłowa z laptopem – efekt rozrzutu przy n = 10.

**`ttt_ecdf_qaoa_n16_eps0.05.png`** (W6)
- Podpis: „Jak wyżej, qaoa_n16, cel 29 SWAP-ów, ε = 0,05.”
- Wnioski: (1) mediana 6,23 s (1 węzeł, 8/10) -> 1,66 s (3 węzły, 9/10), S = 3,74; (2) wszystkie konfiguracje
  wielowęzłowe są szybsze od bazowej.

**Kontrola równej populacji (W9)** – `results/m4/plots-eqpop/ttt_ecdf_<instancja>_eps<ε>.png`, 12 sztuk, każdy z 3 krzywymi
(5080, 5070L, 3060; `P = 65 536`, 10 przebiegów na krzywą).

**`ttt_ecdf_qft_n20_eps0.05.png`** (W9, obowiązkowy)
- Podpis: „Empiryczna dystrybuanta czasu do osiągnięcia celu przy jednakowej populacji `P = 65 536` (qft_n20, cel 687
  SWAP-ów, ε = 0,05, 10 przebiegów na krzywą): RTX 5080, RTX 5070 Laptop i RTX 3060. Przy równej populacji krzywe są
  przesunięte w czasie proporcjonalnie do mocy kart (5080 : 5070L : 3060 = 1 : 0,47 : 0,26).”
- Wnioski: (1) mediany 4,21 s (5080, 9/10), 8,93 s (5070L, 9/10), 13,4 s (3060, 9/10), czyli S = 0,47 i 0,31, E = 0,98 i
  1,03; (2) każda karta ma 9 sukcesów z 10, więc mediany są określone i porównywalne; (3) wybrano tę komórkę, bo jest tą
  samą co W5 i można pokazać, że wcześniejsza przewaga laptopa (8,9 vs 12,9 s) znika przy jednakowej populacji.

**`ttt_ecdf_qaoa_n24_eps0.10.png`** (W9, zamiennik lub opcjonalny)
- Podpis: „Jak wyżej, qaoa_n24, cel 57 SWAP-ów, ε = 0,10.”
- Wnioski: (1) mediany 1,99 s (5080, 10/10), 3,91 s (5070L, 9/10), 6,76 s (3060, 9/10), E = 1,09 i 1,16; (2) druga rodzina
  instancji; niewielka przewaga E > 1 w tej komórce.

**Pozostałe (opcjonalne):** `ttt_ecdf_qft_n12_eps0.05.png` (mediany 0,35–0,84 s, S 0,78–1,84), `ttt_ecdf_qaoa_n24_eps0.05.png`
(komórka dwumodalna: +5070L 74,7 s przy 6/10 sukcesach; dobry przykład do zastrzeżenia o cenzurowaniu).

### 2.4 Iteracja V3.0 -> V3.1 (tylko RTX 5080)

Katalogi: `results/m4/v3.0/plots/` (przed) i `results/m4/v3.1/plots/` (po); te same nazwy plików (`size_eval_time.png`,
`size_gen_time.png`, `lookahead_cost.png`, `pop_throughput.png`, `pop_memory.png`, `threads_speedup.png`,
`nvsmi_AMG-NORTH.png`, `sweep_agg.csv`, `threads_speedup.csv`).

**`size_eval_time.png` przed i po (W8)**
- Podpis: „Czas oceny populacji na RTX 5080 przed (V3.0, przegląd wszystkich `n` kubitów przy każdym SWAP-ie) i po (V3.1,
  lista sąsiadów, `Δ = 3`) zmianie routera lookahead. Wynik algorytmu jest identyczny we wszystkich 234 krokach.”
- Wnioski: (1) przyspieszenie oceny 2,6–4,7× dla `K` = 2…16 (`K = 0`: 1,05–1,22×, to zmienność sesji, kod bez zmian);
  (2) `qft_n27`, `K = 4`: 0,334 -> 0,097 µs na osobnika w tych samych przemiataniach (3,5×).

**`pop_throughput.png` przed i po (opcjonalny)** – `K = 4`: maksimum przepustowości 18,4 -> 44,4 M ocen/s (`P = 1M`, 2,4×).

**Podsumowanie Nsight Compute (zamiast wykresu):** `results/prof-v3/ncu_summary.csv` (V3.0: kolumny `ncu_k0`, `ncu_k4`) i
`results/prof-v3/ncu_summary_v31.csv` (kolumna 0 = V3.0 `ncu_k4`, kolumny 1–2 = V3.1 `ncu_k0`, `ncu_k4`); wartości w tabeli 9.
Surowe `.ncu-rep` są duże i zostają na AMG-NORTH.

## 3. Tabele do przeniesienia

Liczby sprawdzono w `results/plots-m4/sweep_agg.csv`, `results/plots-m4/threads_speedup.csv`,
`results/m4/agg-v2/{aggregate,quality,resources}.csv`, `results/m4/agg-v3-k{0,2,4}/{quality,resources}.csv`,
`results/prof-v3/ncu_summary*.csv`.

### Tabela 2 – czas oceny populacji, `qft_n27` (702 `cx`), `P = 65 536`, V3.1 (sekcja 6.2)

| `K` | RTX 5080 [ms] | RTX 5070 Laptop [ms] | RTX 3060 [ms] | 5080 [µs/osobnik] | koszt względem `K = 0` (5080 / 5070L / 3060) | `1 + K` |
|-----|---------------|----------------------|---------------|-------------------|-----------------------------------------------|---------|
| 0 | 1,22 | 2,14 | 3,54 | 0,019 | 1 | 1 |
| 2 | 3,87 | 6,96 | 11,84 | 0,059 | 3,2 / 3,3 / 3,3 | 3 |
| 4 | 6,07 | 10,98 | 18,56 | 0,093 | 5,0 / 5,1 / 5,2 | 5 |
| 8 | 10,63 | 19,46 | 32,58 | 0,162 | 8,7 / 9,1 / 9,2 | 9 |
| 16 | 20,59 | 39,18 | 63,10 | 0,314 | 16,9 / 18,3 / 17,8 | 17 |

Czas całej generacji (`qft_n27`, ms; 5080 / 5070L / 3060): `K = 0` 1,77 / 3,37 / 5,87; `K = 4` 6,65 / 12,27 / 20,95;
`K = 16` 21,2 / 40,4 / 65,6.

**Tabela 3 – nachylenie log-log czasu oceny względem liczby `cx`** (6 instancji na rodzinę; 5080 / 5070L / 3060)

| `K` | QAOA | QFT |
|-----|------|-----|
| 0 | 0,32 / 0,27 / 0,35 | 0,56 / 0,60 / 0,73 |
| 2 | 0,69 / 0,73 / 0,81 | 0,84 / 0,87 / 0,95 |
| 4 | 0,83 / 0,85 / 0,92 | 0,92 / 0,94 / 0,98 |
| 8 | 1,00 / 1,00 / 1,03 | 0,98 / 1,00 / 1,02 |
| 16 | 1,18 / 1,19 / 1,23 | 1,06 / 1,09 / 1,09 |

Komentarz do tekstu: nachylenie < 1 dla małych `K` wynika ze stałego narzutu (kernel `K = 0` trwa 0,3–1,3 ms). Nachylenie
> 1 dla QAOA przy `K = 16` to hipoteza (liczba SWAP-ów na bramkę rośnie z `n`; instancje QAOA mają `n = 8…26` na tym samym
27-kubitowym grafie), niesprawdzona osobno. Odchylenie standardowe czasu oceny: mediana 0,3–0,9 % średniej (maks. 4–7 %).

### Tabela 4 – przepustowość [M ocen/s], `qft_n12`, faza `pop` (sekcja 6.3)

| `P` | 5080 `K=0` | 5070L `K=0` | 3060 `K=0` | 5080 `K=4` | 5070L `K=4` | 3060 `K=4` |
|-----|-----------|-------------|-----------|-----------|-------------|-----------|
| 4096 | 11,5 | 9,6 | 10,4 | 4,9 | 4,7 | 5,0 |
| 16 384 | 32,8 | 21,9 | 15,5 | 16,3 | 13,1 | 8,6 |
| 65 536 | 56,4 | 28,7 | 17,7 | 34,4 | 18,4 | 10,0 |
| 262 144 | **67,8** | 29,6 | **18,2** | 41,2 | **20,7** | **11,7** |
| 1 048 576 | 66,6 | **30,4** | 16,0 | **44,1** | 19,9 | 10,8 |
| 4 194 304 | 57,0 | 22,5 | 12,4 | 39,3 | 15,7 | 9,4 |

Udział oceny w generacji (`P = 262 144`): `K = 0` 35 % / 25 % / 26 % (5080 / 5070L / 3060), `K = 4` 58 % / 56 % / 54 %. Czas
operatorów CPU na osobnika przy 1 wątku: 143 ns (9950X3D), 172 ns (i7-14650HX), 294 ns (i5-10400). Czas oceny rośnie
liniowo z `P` powyżej nasycenia (16× większe `P`: 14,4× na 5080, 18,0× na 3060, `K = 0`).

### Tabela 5 – przyspieszenie wątków OpenMP (`qft_n12`, `P = 262 144`, `K = 0`; sekcja 6.4)

Czas `ops_time_s` [ms], przyspieszenie S / efektywność E; „wszystkie” = `--threads 0`.

| Wątki | 5080 (9950X3D): ms, S / E | 3060 (i5-10400): ms, S / E | 5070L (i7-14650HX): ms, S / E |
|-------|---------------------------|----------------------------|-------------------------------|
| 1 | 37,49; 1,00 / 1,00 | 76,99; 1,00 / 1,00 | 45,20; 1,00 / 1,00 |
| 2 | 18,85; 1,99 / 0,99 | 38,95; 1,98 / 0,99 | 25,77; 1,75 / 0,88 |
| 4 | 9,72; 3,86 / 0,96 | 20,28; 3,80 / 0,95 | 15,32; 2,95 / 0,74 |
| 8 | 5,75; 6,52 / 0,82 | 13,71; 5,61 / 0,70 | 9,91; 4,56 / 0,57 |
| 16 | 3,46; 10,82 / 0,68 | 13,66; 5,64 / 0,35 (16 > 12 wątków) | 7,53; 6,00 / 0,38 |
| wszystkie | 2,15 (32); 17,45 / 0,55 | 9,77 (12); 7,88 / 0,66 | 5,98 (24); 7,55 / 0,31 |

Powtórzenie na AMG-NORTH w popołudniowej sesji V3.1: zgodność 1–3 % poza 8 wątkami (S 7,54, E 0,94 zamiast 6,52 / 0,82);
dla V3.0 przy 32 wątkach S = 19,3, E = 0,60. Przyspieszenie jest poniżej liniowego przez sekwencyjny elityzm, statystyki,
imigrantów, SMT i pamięć (prawo Amdahla, sekcja 4.3 badania-m4.md).

### Tabela 6 – moc: przepustowość TTT [M ocen/s] (średnia po 10 przebiegach, `K = 0`; sekcja 6.6)

| Konfiguracja | qaoa_n16 | qaoa_n24 | qft_n12 | qft_n20 | stosunek do 5080 |
|--------------|----------|----------|---------|---------|------------------|
| 5080 | 73,4 | 70,9 | 68,6 | 53,2 | 1,00 |
| 3060 (pop 131 072) | 17,6 | 17,9 | 17,4 | 14,4 | 0,24–0,27 |
| 5070L (pop 65 536) | 33,0 | 31,7 | 29,0 | 23,0 | 0,42–0,45 |
| 5080 + 3060 | 94,2 | 88,0 | 85,7 | 68,4 | 1,24–1,28 |
| 5080 + 5070L | 100,8 | 100,5 | 94,1 | 77,3 | 1,37–1,45 |
| 5080 + 5070L + 3060 | 122,1 | 119,0 | 113,5 | 86,1 | 1,62–1,68 |

### Tabela 7 – mediana TTT [s] (liczba sukcesów z 10) i skalowanie 1 -> 3 węzły (sekcja 6.6)

Cel = liczba SWAP-ów `T_ε`. „–” = mediana nieokreślona (< 5 sukcesów).

| Instancja | ε | cel | 1 węzeł: 5080 | 2 węzły: +3060 | 2 węzły: +5070L | 3 węzły |
|-----------|---|-----|---------------|----------------|-----------------|---------|
| qaoa_n16 | 0,10 | 30 | 4,79 (9) | 1,73 (10) | 1,01 (10) | 1,20 (9) |
| qaoa_n16 | 0,05 | 29 | 6,23 (8) | 2,53 (10) | 1,50 (10) | 1,66 (9) |
| qaoa_n16 | 0,02 | 28 | 35,3 (5) | 5,30 (8) | 3,29 (9) | 1,98 (8) |
| qaoa_n24 | 0,10 | 57 | 4,73 (10) | 3,97 (10) | 2,90 (8) | 1,98 (10) |
| qaoa_n24 | 0,05 | 54 | 7,58 (8) | 7,19 (9) | 74,7 (6) | 3,53 (8) |
| qaoa_n24 | 0,02 | 53 | 7,58 (6) | 12,0 (8) | 81,4 (5) | 6,52 (7) |
| qft_n12 | 0,10 | 165 | 0,134 (10) | 0,114 (10) | 0,105 (10) | 0,072 (10) |
| qft_n12 | 0,05 | 158 | 0,653 (10) | 0,840 (10) | 0,627 (10) | 0,354 (10) |
| qft_n12 | 0,02 | 153 | 2,76 (9) | 2,52 (9) | 5,64 (9) | 1,52 (10) |
| qft_n20 | 0,10 | 720 | 0,968 (10) | 0,635 (10) | 0,400 (10) | 0,254 (10) |
| qft_n20 | 0,05 | 687 | 12,9 (9) | 8,80 (8) | 3,01 (10) | 10,0 (7) |
| qft_n20 | 0,02 | 668 | – (1) | – (0) | – (4) | – (2) |

**Tabela 8 – przyspieszenie S / efektywność E względem 1 węzła (5080)**

| Instancja | ε | +3060: S / E | +5070L: S / E | 3 węzły: S / E |
|-----------|---|--------------|---------------|----------------|
| qaoa_n16 | 0,10 | 2,77 / 2,16 | 4,74 / 3,45 | 4,00 / 2,40 |
| qaoa_n16 | 0,05 | 2,47 / 1,92 | 4,15 / 3,02 | 3,74 / 2,25 |
| qaoa_n16 | 0,02 | 6,66 / 5,19 | 10,73 / 7,81 | 17,80 / 10,69 |
| qaoa_n24 | 0,10 | 1,19 / 0,96 | 1,63 / 1,15 | 2,39 / 1,42 |
| qaoa_n24 | 0,05 | 1,05 / 0,85 | 0,10 / 0,07 | 2,14 / 1,28 |
| qaoa_n24 | 0,02 | 0,63 / 0,51 | 0,09 / 0,07 | 1,16 / 0,69 |
| qft_n12 | 0,10 | 1,18 / 0,94 | 1,27 / 0,93 | 1,86 / 1,13 |
| qft_n12 | 0,05 | 0,78 / 0,62 | 1,04 / 0,76 | 1,84 / 1,11 |
| qft_n12 | 0,02 | 1,10 / 0,88 | 0,49 / 0,36 | 1,82 / 1,10 |
| qft_n20 | 0,10 | 1,52 / 1,19 | 2,42 / 1,67 | 3,82 / 2,36 |
| qft_n20 | 0,05 | 1,46 / 1,14 | 4,29 / 2,95 | 1,29 / 0,80 |
| qft_n20 | 0,02 | – / – | – / – | – / – |

Podsumowanie (średnia geometryczna po komórkach z określoną medianą; 11 z 12 komórek, `qft_n20`, ε = 0,02 odpada):

| Konfiguracja | S (ε 0,10 / 0,05 / 0,02) | S ogółem | E ogółem | komórek z E > 1 | komórek z S < 1 | sukcesy (z 120) |
|--------------|--------------------------|----------|----------|-----------------|-----------------|-----------------|
| 5080 + 3060 | 1,56 / 1,31 / 1,66 | 1,49 | 1,18 | 5 z 11 | 2 | 102 |
| 5080 + 5070L | 2,21 / 1,17 / 0,79 | 1,32 | 0,95 | 6 z 11 | 3 | 101 |
| 3 węzły | 2,87 / 2,09 / 3,35 | **2,67** | **1,61** | 9 z 11 | **0** | 100 |

Sukcesy 1 węzła (5080): 95 z 120. Względem liczby węzłów (S / 3) średnia geometryczna dla 3 węzłów wynosi 0,89 (sprawdzone).

**Porównanie typów GPU, konfiguracje jednowęzłowe (mediana TTT [s], sukcesy; populacje różne, zob. zastrzeżenia).**

| Instancja | ε | 5080 | 5070 Laptop | 3060 |
|-----------|---|------|-------------|------|
| qaoa_n16 | 0,10 | 4,79 (9) | 11,9 (7) | 9,27 (8) |
| qaoa_n16 | 0,05 | 6,23 (8) | 96,1 (5) | 33,7 (6) |
| qaoa_n16 | 0,02 | 35,3 (5) | 96,1 (5) | – (3) |
| qaoa_n24 | 0,10 | 4,73 (10) | 3,91 (9) | 12,8 (9) |
| qaoa_n24 | 0,05 | 7,58 (8) | 18,5 (6) | 26,0 (7) |
| qaoa_n24 | 0,02 | 7,58 (6) | 28,6 (6) | 27,1 (6) |
| qft_n12 | 0,10 | 0,134 (10) | 0,223 (10) | 0,414 (10) |
| qft_n12 | 0,05 | 0,653 (10) | 0,780 (10) | 1,34 (10) |
| qft_n12 | 0,02 | 2,76 (9) | 4,04 (9) | 30,7 (8) |
| qft_n20 | 0,10 | 0,968 (10) | 0,867 (10) | 1,46 (10) |
| qft_n20 | 0,05 | 12,9 (9) | 8,93 (9) | 20,8 (9) |
| qft_n20 | 0,02 | – (1) | – (1) | – (2) |

Średnia geometryczna S względem 5080: 5070L 0,52 (11 komórek), 3060 0,33 (10 komórek); odpowiadające E: 1,18 i 1,31.
Słabsze karty są więc wolniejsze, ale mniej, niż wynika z mocy; w kilku komórkach laptop bije 5080 (`qaoa_n24` ε 0,10:
3,91 vs 4,73 s; `qft_n20` ε 0,10 i 0,05: 0,87 vs 0,97 s oraz 8,9 vs 12,9 s). **Do sprawozdania zamiast tej tabeli użyć
tabeli z równą populacją (sekcja 3.1); ta tabela miesza typ karty z populacją.**

### 3.1 Porównanie kart przy równej populacji (P = 65 536)

Kampania kontrolna `results/runs-eqpop` (`rtx5080`, `rtx3060`, `rtx5070`): wszystkie karty z `P = 65 536`, `K = 0`, jeden
węzeł na konfigurację, te same cele z pilotażu co w `runs-v2`, 10 powtórzeń × 4 instancje × 3 progi, limit 120 s; wszystkie
120 przebiegów `valid`. Binarka z `main` `d1f8a10` (V3.1). Przebiegi 5080 i 3060 uruchomiono 2026-12-14 (popołudnie, równolegle
na dwóch maszynach); `rtx5070` to kopia nocnych przebiegów `runs-v2/rtx5070` (już `P = 65 536`, ta sama binarka).
Agregat: `results/m4/agg-eqpop/aggregate.csv`; wykresy: `results/m4/plots-eqpop/`. Źródło prawdy: [badania-m4.md](badania-m4.md), 6.6a.

**Tabela 6a – przepustowość [M ocen/s], `P = 65 536`** (średnia po 10 przebiegach)

| Karta | qaoa_n16 | qaoa_n24 | qft_n12 | qft_n20 | średnia | stosunek do 5080 |
|-------|----------|----------|---------|---------|---------|------------------|
| 5080 | 69,2 | 67,9 | 63,2 | 47,9 | 62,0 | 1,00 |
| 5070L | 33,0 | 31,7 | 29,0 | 23,0 | 29,2 | 0,471 |
| 3060 | 16,0 | 17,1 | 17,1 | 14,5 | 16,2 | 0,261 |

**Tabela 7a – mediana TTT [s] (sukcesy z 10), S i E względem 5080 przy tej samej populacji.** „–” = mediana nieokreślona.

| Instancja | ε | 5080 | 5070L | S / E | 3060 | S / E |
|-----------|---|------|-------|-------|------|-------|
| qaoa_n16 | 0,10 | 5,89 (8) | 11,9 (7) | 0,50 / 1,04 | 28,1 (5) | 0,21 / 0,91 |
| qaoa_n16 | 0,05 | 46,1 (7) | 96,1 (5) | 0,48 / 1,00 | – (3) | – |
| qaoa_n16 | 0,02 | 46,1 (6) | 96,1 (5) | 0,48 / 1,00 | – (2) | – |
| qaoa_n24 | 0,10 | 1,99 (10) | 3,91 (9) | 0,51 / 1,09 | 6,76 (9) | 0,29 / 1,16 |
| qaoa_n24 | 0,05 | 9,07 (6) | 18,5 (6) | 0,49 / 1,05 | 41,3 (6) | 0,22 / 0,87 |
| qaoa_n24 | 0,02 | 14,1 (6) | 28,6 (6) | 0,49 / 1,06 | 66,6 (5) | 0,21 / 0,84 |
| qft_n12 | 0,10 | 0,083 (10) | 0,223 (10) | 0,37 / 0,81 | 0,273 (10) | 0,30 / 1,12 |
| qft_n12 | 0,05 | 0,372 (10) | 0,780 (10) | 0,48 / 1,04 | 1,26 (10) | 0,30 / 1,10 |
| qft_n12 | 0,02 | 1,95 (10) | 4,04 (9) | 0,48 / 1,05 | 6,55 (9) | 0,30 / 1,10 |
| qft_n20 | 0,10 | 0,397 (10) | 0,867 (10) | 0,46 / 0,95 | 1,33 (10) | 0,30 / 0,98 |
| qft_n20 | 0,05 | 4,21 (9) | 8,93 (9) | 0,47 / 0,98 | 13,4 (9) | 0,31 / 1,03 |
| qft_n20 | 0,02 | – (1) | – (1) | – | – (1) | – |

| Karta | komórek z S | S (średnia geom.) | E (średnia geom.) | zakres E | komórek z E > 1 | sukcesy (z 120) |
|-------|-------------|-------------------|-------------------|----------|-----------------|-----------------|
| 5070L | 11 | 0,472 | 1,003 | 0,81–1,09 | 8 | 87 |
| 3060 | 9 | 0,268 | 1,006 | 0,84–1,16 | 5 | 79 |
| 5080 (baza) | – | 1 | 1 | – | – | 93 |

**Wniosek do tekstu.**

- Przy równej populacji TTT skaluje się z mocą karty prawie dokładnie: E ≈ 1,00 (5070L 1,003; 3060 1,006), a S ≈ stosunek
  przepustowości (0,472 vs 0,471 i 0,268 vs 0,261). Wcześniejsze anomalie (laptop bijący 5080 w kilku komórkach; S 0,52 / 0,33
  przy stosunku mocy 0,43 / 0,26, czyli E 1,18 / 1,31) wynikały z różnych populacji (262 144 / 131 072 / 65 536), a nie z
  typu karty. **Rozmiar populacji jest zmienną zakłócającą, typ GPU już nie.**
- Większa populacja nie jest lepsza na jednostkę czasu dla tych celów: mediana TTT 5080 z `P = 65 536` jest krótsza niż z
  `P = 262 144` (`agg-v2`) w 6 z 11 komórek z określoną medianą, średnia geometryczna stosunku 0,91. Wyraźnie krótsza dla QFT
  (`qft_n20` ε 0,05: 4,21 vs 12,9 s; ε 0,10: 0,40 vs 0,97 s), dłuższa lub zbliżona dla części komórek QAOA
  (`qaoa_n16` ε 0,05: 46,1 vs 6,23 s – komórka zaszumiona; `qaoa_n24` ε 0,02: 14,1 vs 7,58 s). Przepustowość 5080 spada przy
  tym tylko o ok. 7 % (qft_n12: 63,2 vs 68,6; qft_n20: 47,9 vs 53,2 M/s). Uwaga: przebiegi `agg-v2` dla 5080 to binarka V2,
  a kontrolne V3.1 (`K = 0` identyczny wynik), więc porównanie zawiera też zmienność sesji.
- Komórki z małą liczbą sukcesów są nieokreślone lub zaszumione: `qft_n20`, ε = 0,02 – 1/10 na każdej karcie; 3060 w
  `qaoa_n16` ε 0,05 i 0,02 – 3 i 2 sukcesy; mediany z 5–7 sukcesami (np. `qaoa_n16` 5080: 46,1 s; 5070L: 96,1 s w obu
  progach) są niestabilne. Wnioski opieramy na średniej geometrycznej i przepustowości, nie na pojedynczych komórkach.
- Zastrzeżenie: przebiegi 5070L pochodzą z nocnej sesji, 5080 i 3060 z popołudnia 2026-12-14; brak sparowania w jednej sesji.

**Rekomendacja rysunku (W9).** Obowiązkowy: `results/m4/plots-eqpop/ttt_ecdf_qft_n20_eps0.05.png` (9/10 sukcesów na każdej
karcie, ta sama komórka co W5; opis w sekcji 2.3). Zamiennik/opcja: `ttt_ecdf_qaoa_n24_eps0.10.png` (10/10, 9/10, 9/10).
Pozostałe 10 wykresów zostaje w archiwum.

### Tabela 9 – jakość V3: liczba SWAP-ów po 120 s (3 węzły, 4 instancje × 10 ziaren; sekcja 6.8)

Min / mediana / maks. po 10 ziarnach; SABRE: min / mediana z `results/baseline/sabre.csv` (10 ziaren Qiskit).

| Instancja | SABRE min / med. | `K = 0` | `K = 2` | `K = 4` |
|-----------|------------------|---------|---------|---------|
| qaoa_n16 | 19 / 20 | 25 / 27 / 32 | 22 / 23,5 / 26 | 20 / 22 / 27 |
| qaoa_n24 | 35 / 41 | 44 / 51,5 / 57 | 41 / 44 / 49 | 39 / 44,5 / 50 |
| qft_n12 | 51 / 53 | 150 / 150 / 154 | 55 / 55 / 55 | 54 / 54 / 54 |
| qft_n20 | 170 / 177 | 664 / 671,5 / 693 | 172 / 173 / 174 | 171 / 171,5 / 174 |

Stosunek najlepszego wyniku GA do SABRE-min (z `quality.csv`; w nawiasie mediana GA / mediana SABRE):

| Instancja | `K = 0` | `K = 2` | `K = 4` |
|-----------|---------|---------|---------|
| qaoa_n16 | 1,32 (1,35) | 1,16 (1,18) | 1,05 (1,10) |
| qaoa_n24 | 1,26 (1,26) | 1,17 (1,07) | 1,11 (1,09) |
| qft_n12 | 2,94 (2,83) | 1,08 (1,04) | 1,06 (1,02) |
| qft_n20 | 3,91 (3,79) | 1,01 (0,98) | 1,01 (0,97) |

Koszt: liczba ocen w 120 s (suma po 3 rangach, średnia po 10 przebiegach, miliardy; w nawiasie udział względem `K = 0`):

| Instancja | `K = 0` | `K = 2` | `K = 4` |
|-----------|---------|---------|---------|
| qaoa_n16 | 13,57 | 11,42 (0,84) | 10,27 (0,76) |
| qaoa_n24 | 13,30 | 10,32 (0,78) | 8,44 (0,64) |
| qft_n12 | 13,23 | 10,71 (0,81) | 9,04 (0,68) |
| qft_n20 | 10,85 | 6,40 (0,59) | 4,74 (0,44) |

Wnioski do tekstu:

- Lookahead zamyka lukę do SABRE, szczególnie dla QFT (150 -> 54, 664 -> 171). Różnice `K = 0` vs `K = 2` i `K = 4` są
  istotne (Mann–Whitney, dwustronny, 10 ziaren: p = 4·10⁻⁵…4·10⁻³ dla wszystkich 4 instancji).
- **GA nie bije SABRE-min** w żadnym z 120 przebiegów (najbliżej: `qft_n20` 171 vs 170, `qaoa_n16` 20 vs 19). Względem
  mediany SABRE: `qft_n20` 10/10 przebiegów `K = 2` i `K = 4` <= 177; dla `qft_n12` mediana GA (54) jest **gorsza** od
  mediany SABRE (53). Sformułowanie „mediana lepsza od SABRE dla QFT” jest prawdziwe tylko dla `qft_n20`.
- `K = 4` vs `K = 2`: niższa mediana w 3 z 4 instancji (wyjątek `qaoa_n24`, p = 0,84), istotnie lepszy dla QFT; wykonuje
  mniej ocen (0,64× wobec 0,76×), a nie jest gorszy. **Rekomendacja: `K = 4`.** `K = 8, 16` w przemiataniu 30 generacji
  były gorsze dla QFT (`qft_n27`: 438 i 476 wobec 352), w kampanii 120 s nie badane.
- Plateau QFT: `qft_n12` daje 10 z 10 identycznych wyników (55 dla `K = 2`, 54 dla `K = 4`) – pozostała luka do SABRE to
  jakość heurystyki okna routera (hipoteza), nie przeszukiwanie permutacji.

### Tabela 10 – pamięć i sieć (sekcja 6.7)

| Wielkość | Wartość | Źródło |
|----------|---------|--------|
| VRAM (`gpu_alloc_bytes`), rank 0 (5080, `P = 262 144`) | 8,13 MB (8 128 099–8 128 763 B zależnie od instancji), zgodne z modelem co do bajta | `agg-v3-k*/resources.csv` |
| VRAM, 3060 / 5070L (TTT) | 4,06 MB / 2,03 MB | `agg-v2/resources.csv` |
| VRAM przy `P = 4 194 304` | 130,0 MB (130 025 227 B) | `sweep_agg.csv` |
| RSS hosta (`peak_rss_bytes`) | rank 0 (V3): ok. 138,6–138,8 MB; 3060: 135,0 MB; 5070L: 138,9 MB | `resources.csv` |
| RSS przy `P = 4 194 304` | 382 MB (5080) / 387 MB (3060) / 395 MB (5070L) | `sweep_agg.csv` |
| migracja, wysyłanie na rank 0 | 11,8–14,0 B/s (`K = 4`); 11,3–16,4 B/s po wszystkich komórkach `K` × instancja | `resources.csv` |
| migracja, odbiór na rank 0 | 10,7–13,5 B/s (`K = 4`); 10,7–15,2 B/s po wszystkich komórkach | `resources.csv` |
| liczba migracji | rank 0: 48 wiadomości po 31 B (`n + 4`) = 1488 B w 120 s (przykładowy przebieg) | `runs-v3-k4/.../qaoa_n16/target-1/rep1/summary.json` |
| konfiguracje jednowęzłowe | 0 B/s | `resources.csv` |

Weryfikacja wzoru VRAM `P·n + 4P + 2n² + n·Δ + 2G` (n = 27, `n·Δ` = 81, `2n²` = 1458): `5080, P = 262 144`: `qft_n12`
8 128 267, `qaoa_n16` 8 128 099, `qft_n20` 8 128 763; `3060, P = 131 072`: 4 065 035 (`qft_n12`), 4 064 867 (`qaoa_n16`);
`5070L, P = 65 536`: 2 033 419 (`qft_n12`), 2 033 251 (`qaoa_n16`); wszystkie zgodne z pomiarem. Różnica 0 B we wszystkich
540 krokach `size` i 36 krokach `pop` na host. RSS: regresja liniowa po `P` daje 61,99 / 61,96 / 62,01 B na osobnika
(model `2n + 8 = 62`), wyraz wolny 122,1 / 126,9 / 134,8 MB (5080 / 3060 / 5070L).

Wniosek o sieci: rank 0 wysyła ok. 12–16 B/s, cały system (3 wyspy, topologia `all`) rzędu 40–50 B/s, łącze ma 125 MB/s,
czyli ułamek rzędu 10⁻⁷. Migracja jest pomijalna, więc suma przepustowości wysp odpowiada rzeczywistej mocy systemu.

### Tabela 11 – iteracja V3.0 -> V3.1: profil Nsight Compute, RTX 5080, `qft_n12`, `P = 65 536` (sekcja 5.2)

Źródło: `results/prof-v3/ncu_summary.csv`, `ncu_summary_v31.csv` (wartości sprawdzone).

| Metryka | zachłanny `K = 0` (V3.1) | lookahead `K = 4`, V3.0 | lookahead `K = 4`, V3.1 |
|---------|--------------------------|-------------------------|-------------------------|
| czas kernela | 0,205 ms | 4,01 ms | **1,09 ms** (3,7× szybciej) |
| instrukcje | 39,4 M | 1742,9 M | **412,7 M** (4,2× mniej) |
| odczyty ze współdzielonej | 8,6 M | 186,5 M | **68,1 M** (2,7× mniej) |
| aktywne wątki w warpie (z 32) | 18,7 | 4,6 | 6,3 |
| IPC | 1,32 | 2,76 | 2,56 |
| rejestry na wątek | 32 | 33 | 32 |
| pamięć lokalna (load / store), DRAM | 0 / 0, 3,3 % | 0 / 0, 1,2 % | 0 / 0, 0,8 % |
| główne przyczyny stalli | short_scoreboard 49 %, mio_throttle 18 %, wait 16 % | short_scoreboard 36 %, wait 30 %, selected 13 % | short_scoreboard 47 %, wait 24 %, selected 12 % |

Wartość odniesienia V3.0 `K = 0` (`ncu_summary.csv`): 0,20 ms, 39,6 M instrukcji, 18,8 aktywnych wątków, IPC 1,36.

**Diagnoza.** `route_lookahead()` w V3.0 przy każdym SWAP-ie przeglądał wszystkie `n_phys` = 27 kubitów (test `dist[p][w] == 1`)
dla obu stron, zanim oceniał co najwyżej `2Δ` kandydatów; wątki warpu rozchodziły się (4,6 z 32 aktywnych), a kernel miał
44× więcej instrukcji niż zachłanny. **Zmiana:** `Device` dostaje listę sąsiadów (`n·Δ` = 81 B), router iteruje po co najwyżej
`Δ = 3` sąsiadach; kolejność kandydatów bez zmian, więc wynik identyczny. **Weryfikacja:** test `test_lookahead_matches_full_scan`,
`best` identyczny w 234/234 krokach przemiatania. Złożoność na SWAP spada z `O(n + Δk)` do `O(Δ(1 + k))`.

**Tabela 12 – przyspieszenie oceny V3.0 -> V3.1** (przemiatanie `size`, `P = 65 536`, RTX 5080, zakres po 12 instancjach):

| `K` | 0 | 2 | 4 | 8 | 16 |
|-----|---|---|---|---|----|
| przyspieszenie | 1,05–1,22× | 2,6–4,7× | 2,7–4,1× | 2,6–3,7× | 2,6–3,6× |

Dla `K = 0` kod nie zmienił się; różnica to zmienność sesji. Przepustowość (`qft_n12`, `K = 4`): maksimum 18,4 -> 44,4 M ocen/s
(2,4×). Pamięć GPU: +81 B (tablica sąsiadów).

## 4. Złożoność (RAM / PRAM) i kontrola empiryczna (sekcja 4 sprawozdania)

Oznaczenia: `G` – liczba bramek `cx`; `n` = 27 (liczba kubitów fizycznych); `D` = 12 (średnica grafu Falcon27; bramka kosztuje
najwyżej `D - 1` SWAP-ów); `Δ` = 3 (maks. stopień, heavy-hex); `k` – głębokość lookahead; `P` – populacja; `e` – liczba elit;
`t` – rozmiar turnieju; `R` – liczba rang; `T` – liczba wątków OpenMP; `g` – liczba generacji; `W` – liczba współbieżnie
rezydentnych wątków GPU (SM × wątki na SM, ograniczone pamięcią współdzieloną). `dist` i `next_hop` liczymy raz (BFS).

### Tabela 13 – podsumowanie złożoności

| Element | Czas RAM | PRAM (CREW) | Pamięć |
|---------|----------|-------------|--------|
| router zachłanny (`K = 0`), 1 osobnik | `O(G·D)` | – | tablice wspólne `O(n² + G)`, na osobnika `O(n)` |
| router lookahead (`K = k > 0`), 1 osobnik | `O(G·D·Δ·(1+k))` (V3.1; V3.0: `O(G·D·(n + Δ·k))`) | – | j.w. plus `O(n·Δ)` |
| ocena populacji | `O(P·G·D)` / `O(P·G·D·Δ·(1+k))` | `O(G·D)` / `O(G·D·Δ·(1+k))` na `P` procesorach, praca `O(P·G·D)` (optymalna) | `P·n + 4P + 2n² + n·Δ + 2G` B na GPU |
| generacja na CPU (operatory) | `O(P·t + P·n + P·log e)`, dominuje `O(P·n)` | `O(P·(t + n)/T)`; część sekwencyjna (elityzm, statystyki, imigranci) `O(P·log e)` ogranicza S | host: `2·P·n + 8·P` B |
| migracja | wiadomość `n + 4` B (31 B); `all`: `O(R²·n)` B na zdarzenie w systemie; `ring`: `O(R·n)` | asynchroniczna, bez bariery | `O(n)` na wiadomość |
| cały przebieg | `O(g·(P·G·D + P·n + P·log e))`; z lookahead `O(g·(P·G·D·Δ·(1+k) + P·n))` | – | – |
| pamięć współdzielona na blok (GPU) | – | – | `O(n² + n·Δ + G + B·n)`, limit 48 KiB: dla `n = 27` ok. 16 780 bramek; `qft_n27`: 16 984 B |

Uzasadnienie CREW: osobniki są niezależne, brak zapisów do wspólnych komórek; `dist`, `next_hop`, `pairs` są tylko czytane
współbieżnie. Rzeczywisty GPU nie jest PRAM-em z `P` procesorami: współbieżnych wątków jest `W << P`, więc czas oceny to
w przybliżeniu `⌈P / W⌉ · O(G·D·…)` (liniowy w `P` powyżej nasycenia, prawie stały poniżej). Dodatkowo rozbieżność warpu
(czas = maksimum po 32 osobnikach) przybliża czas do pesymistycznego `G·D` niż typowego `G·2,5`. Model wyspowy: czas generacji
wyznacza najwolniejsza wyspa, ale wyspy nie czekają na siebie.

### Tabela 14 – kontrola modelu pomiarem (sekcja 6.5)

| Przewidywanie | Wynik | Zgodność |
|---------------|-------|----------|
| czas oceny liniowy w `G` | nachylenie log-log 0,98–1,00 (`K = 8`), 0,83–1,23 (`K` 4…16); mniejsze dla `K = 0` (narzut) | tak, z zastrzeżeniem narzutu stałego |
| koszt lookahead `∝ (1 + k)` | `qft_n27`: 3,2 / 5,0 / 8,7 / 16,9 wobec 3 / 5 / 9 / 17 | tak (do 8 %) |
| czas oceny liniowy w `P` powyżej nasycenia | 14,4–18,0× przy 16× większym `P` | tak |
| nasycenie przy małym `P` | czas prawie stały poniżej `P` ok. 16 384 (5080: 0,188 ms przy 4096, 0,215 ms przy 16 384) | tak |
| pamięć GPU `P·n + 4P + 2n² + n·Δ + 2G` | różnica 0 B w 540 krokach `size`, 36 krokach `pop` na host i w przebiegach TTT | dokładnie |
| pamięć hosta `2n + 8 = 62 B` na osobnika + stała | regresja: 61,99 / 61,96 / 62,01 B; stała 122–135 MB | tak (stała zależy od hosta) |
| przyspieszenie wątków poniżej liniowego | E = 0,55 / 0,66 / 0,31 dla wszystkich wątków | tak |
| V3.1: koszt SWAP-a `O(Δ(1+k))` zamiast `O(n + Δk)` | 2,6–4,7× szybsza ocena, 4,2× mniej instrukcji | tak |

Uwaga do tekstu: nachylenie QAOA > 1 przy `K = 16` (1,18–1,23) wynika prawdopodobnie ze zmiennego `D_eff` (hipoteza).

## 5. Zastrzeżenia, które trzeba zapisać (sekcja „Zagrożenia trafności”)

1. **Mieszane pliki wykonywalne w B5.** Przebiegi `rtx5080`, `rtx5080+rtx3060`, `rtx5080+rtx5070`, `rtx5080+rtx5070+rtx3060`
   w `results/runs-v2` (160 przebiegów) wykonano wcześniej binarką **V2**, a `rtx3060` i `rtx5070` tej nocy binarką **V3.1
   z `K = 0`** (80 przebiegów). Dla `K = 0` router jest zachłanny i wynik co do bitu taki sam, ale sesje (zegary,
   temperatura, obciążenie tła, zwłaszcza laptopa) i brak sparowania w jednej sesji to jedyne różnice.
2. **Różne populacje na kartach (5080: 262 144, 3060: 131 072, 5070L: 65 536)** – w TTT z `runs-v2` typ karty jest
   zmieszany z rozmiarem populacji. **Zmienna kontrolowana** kampanią z `P = 65 536` (sekcja 3.1): E ≈ 1,00, więc wnioski o
   typie GPU opieramy na 3.1, a nie na tabeli porównania typów z `runs-v2`. Różnice `gpu_alloc_bytes` między hostami
   wynikają wyłącznie z `P`. Pozostaje zastrzeżenie o sesjach kampanii kontrolnej (5070L z nocy, 5080 i 3060 z popołudnia) i
   o binarce (5080 w `agg-v2` to V2, w kontroli V3.1).
3. **Efektywność superliniowa (E > 1) nie oznacza idealnego skalowania.** TTT to metryka przeszukiwania stochastycznego, a
   nie czas stałej pracy: wyspy o różnych populacjach i ziarnach z migracją zwiększają różnorodność, więc `S / throughput`
   mierzy zarazem moc i „jakość poszukiwań”. Dodatkowo mniejsze populacje na słabszych kartach dają więcej generacji na
   sekundę (hipoteza: szybsza zbieżność przy niskich progach). Zwiększenie liczby wysp zmienia sam algorytm. Ponadto E jest
   liczona względem zmierzonej mocy, a nie liczby węzłów (względem liczby węzłów 3 węzły: 0,89).
4. **Komórki zaszumione i cenzurowane (n = 10).** `qft_n20`, ε = 0,02: 0–4 sukcesy, mediana nieokreślona. Przy 5/10
   sukcesach mediana to największy z udanych czasów (stąd identyczne 96,1 s dla `qaoa_n16` 5070L przy ε 0,05 i 0,02, oraz
   `qaoa_n24` +5070L: 81,4 s przy Q1 8,2 s, rozkład dwumodalny). Jedna zmieniona obserwacja przesuwa takie mediany o
   rząd wielkości; stąd skrajne S (0,09–0,10 oraz 17,8). Czasy < 1 s (`qft_n12`, ε = 0,10: 0,07–0,13 s) to kilka generacji.
   Nie podajemy przedziałów ufności ani testów dla TTT.
5. **Migracja zmierzona tylko na rank 0.** Tylko rank 0 ma `summary.json` z polami `migration_bytes_*`; wartości 12–16 B/s
   dotyczą rank 0, a dla pozostałych rang zakładamy porównywalny ruch (liczniki rang 1 i 2 w `run_r1.csv`, `run_r2.csv`:
   68 i 48 wysłanych migrantów w przykładowym przebiegu).
6. **Zmienność sesji ok. 5–10 %.** Przemiatania powtórzone w innej sesji dają różnice rzędu 5–10 % (wątki: 8 wątków 6,52 vs
   7,54; `K = 0`: 1,05–1,22× między V3.0 a V3.1 przy niezmienionym kodzie). Przemiatania hostów uruchomiono jednocześnie
   (tło niekontrolowane). Tylko 3 powtórzenia w fazach `size`/`pop`/`threads`, ale odchylenie czasu oceny to mediana < 1 %.
7. **Laptop.** SW power cap w 34 z 67 próbek aktywnych, zegar 1087–2767 MHz, łącze PCIe x8; wyniki laptopa są niższe i
   bardziej zmienne.
8. **`evals_per_s`** to średnia skumulowana z ostatniej generacji – porównywalna między przebiegami, nie jest przepustowością
   chwilową.
9. **Hipotezy bez pomiaru** (wymieniać jako hipotezy): przyczyna nachylenia QAOA > 1; przyczyna słabej efektywności laptopa
   (rdzenie E, turbo); spadek przepustowości przy `P = 4M` (zbiór roboczy poza cache); plateau QFT jako jakość routera.
10. **Jeden nieprzewidziany przebieg:** `qaoa_n24`, `K = 0`, `rep10`: 9,9 mld ocen wobec ok. 13,7 mld w pozostałych (przyczyna
    niewyjaśniona; rozrzut liczby ocen w tej komórce 9 %, w pozostałych 0,3–1,7 %).
11. **Minima w porównaniu z SABRE.** SABRE-min i GA-min liczone z 10 ziaren po obu stronach, więc minima porównujemy z
    ostrożnością (więcej ziaren mogłoby przesunąć minimum o 1 SWAP).

## 6. Odtwarzalność

**Commity.**

| Co | Commit | Źródło |
|----|--------|--------|
| nocna kampania (przemiatania, B5 jednowęzłowe, V3 `K` = 0/2/4) | `main`, `d1f8a10` (V3.1) | `results/m4/night.log` |
| kampania kontrolna z równą populacją (5080, 3060; 5070L z nocy) | `main`, `d1f8a10` (V3.1) | `results/runs-eqpop`, `results/m4/agg-eqpop` |
| V3.1 (popołudniowe przemiatanie RTX 5080, ncu V3.1) | `4051293` | `results/m4/v3.1/COMMIT.txt` |
| V3.0 (przemiatanie i ncu przed zmianą routera) | `41b4681` | `results/m4/v3.0/COMMIT.txt` |

Ziarna: numer powtórzenia (przemiatania i TTT), 1–10 (V3). Cele TTT z `results/pilot/targets.csv`. Wyniki V3.0 i V3.1
są identyczne co do `best` w 234/234 krokach; V3.1 noc vs popołudnie także 234/234 (determinizm); czasy zmieniają się o 1–4 %
mediany. Wszystkie 240 przebiegów TTT, 120 przebiegów jakości i 120 przebiegów kontroli równej populacji `valid`.

**Polecenia (z oknem uv w katalogu repozytorium; kampanie uruchamiane z okna `hpc` na AMG-NORTH, rank 0).**

```powershell
# plany kampanii (okno uv)
uv run python -m qmap.experiments plan --cluster data\cluster.json --targets-from results/pilot/targets.csv --configs rtx3060 rtx5070 --reps 10 --max-time 120 --out results/runs-v2 --script run_m4_single.ps1
foreach ($k in 0, 2, 4) {
  uv run python -m qmap.experiments plan --cluster data\cluster.json --configs rtx5080+rtx5070+rtx3060 --instances qft_n12 qft_n20 qaoa_n16 qaoa_n24 --target -1 --reps 10 --max-time 120 --lookahead $k --out results/runs-v3-k$k --script run_v3_k$k.ps1
}

# kontrola równej populacji (okno uv): kopia cluster.json z pop = 65536 dla każdego hosta (<cluster-eqpop.json>)
foreach ($c in 'rtx5080', 'rtx3060') {
  uv run python -m qmap.experiments plan --cluster <cluster-eqpop.json> --targets-from results/pilot/targets.csv --configs $c --reps 10 --max-time 120 --out results/runs-eqpop --script run_eqpop_$c.ps1
}
# rtx5070: kopia results\runs-v2\rtx5070 do results\runs-eqpop\rtx5070 (już P = 65536)
uv run python -m qmap.experiments aggregate --runs results\runs-eqpop --out results\m4\agg-eqpop

# noc: przemiatania na 3 hostach + kampanie (okno hpc, AMG-NORTH)
.\scripts\night-m4.ps1

# pojedyncze przemiatanie węzła
.\scripts\sweep-node.ps1

# zebranie wyników i wykresy przemiatań
.\scripts\collect-results.ps1 -Cluster data\cluster.json -Path results\m4\sweep
uv run python -m qmap.experiments sweep-plot --sweep results\m4\sweep --out results\plots-m4

# agregaty TTT i jakości
uv run python -m qmap.experiments aggregate --runs results\runs-v2 --out results\v2
foreach ($k in 0, 2, 4) { uv run python -m qmap.experiments aggregate --runs results\runs-v3-k$k --out results\v3-k$k }

# profil ncu V3.1 (konsola administratora, ERR_NVGPUCTRPERM)
foreach ($k in 0,4) { ncu --set full -k regex:fitness -c 3 -o results\prof-v3\ncu_k$k build\Release\qmap_ga.exe --instance data\instances\qft_n12.qasm --device data\devices\falcon27.json --pop 65536 --generations 3 --seed 1 --lookahead $k }
```

Domyślne parametry `sweep-node.ps1`: faza `size` – 12 instancji, `K` 0/2/4/8/16, `P = 65 536`, 180 kroków; faza `pop` –
`qft_n12`, `K` 0/4, `P` 4096…4 194 304 (×4), 36 kroków; faza `threads` – `qft_n12`, `K = 0`, `P = 262 144`, wątki 1/2/4/8/16/0,
18 kroków. Łącznie 234 kroki na host, wszystkie `ok` (3 × 234 = 702, 0 pominiętych przez TDR). Faktyczny czas przemiatania:
87 s (AMG-NORTH), ok. 3 min (PS04), ok. 2 min (laptop). Tabele i wykresy bierzemy z `results/plots-m4/` i
`results/m4/agg-*`; surowe kroki: `results/m4/sweep/<host>/`.

## 7. Pokrycie wymagań M4 (mapa na sekcje sprawozdania)

| Wymaganie | Gdzie w tym dokumencie | Wykresy / tabele |
|-----------|------------------------|------------------|
| cel, metodyka, konfiguracja | sekcja 1, tabela 1 | – |
| wpływ rozmiaru problemu na czas | 2.2, tabele 2–3 | W1, `size_gen_time.png` |
| wpływ głębokości lookahead (koszt, jakość) | 2.2, tabele 2, 9 | W2; tabela 9 |
| liczba jednostek: wątki OpenMP | tabela 5 | W4 |
| liczba i typ jednostek: karty, węzły | tabele 4, 6–8, 6a–7a (równa populacja, 3.1) | W3, W5, W6, W9 |
| czas | tabele 2, 4, 5, 7, 9 | W1–W6 |
| pamięć (RAM, VRAM) | tabela 10, tabela 14 | W7 |
| sieć | tabela 10 | – |
| skalowanie 1 węzeł -> system: przyspieszenie i efektywność | tabele 7–8 | W5, W6 |
| złożoność w RAM/PRAM + kontrola | sekcja 4 (tabele 13–14) | – |
| iteracja V3.0 -> V3.1 | tabele 11–12 | W8 |
| odtwarzalność | sekcja 6 | – |
| zastrzeżenia | sekcja 5 (pkt 2: populacja kontrolowana w 3.1) | – |

## Kontrola liczb

Sprawdzono z plikami CSV i nie znaleziono rozbieżności, które zmieniałyby wnioski. Drobne uwagi dla autora tekstu:

- Zakres RSS rank 0 (V3): w badania-m4.md „138,3–139,4 MB” (zakres po przebiegach?); średnie w `resources.csv` to
  138,56–138,78 MB. W tym dokumencie podano średnie z `resources.csv`.
- Sekcja 5.8 badania-m4.md: „`K = 4` nasyca się przy ok. 20 M/s” dla V3.0, a sekcja 5.9: „maksimum 18,4 -> 44,4 M ocen/s
  (`P = 1M`)”. W `results/m4/v3.0/plots/sweep_agg.csv` maksimum V3.0 `K = 4` to 20,4 M/s (inne `P` niż 1M); 18,4 to wartość
  przy `P = 1M`. Przy cytowaniu użyć „18,4 przy P = 1M” albo „20,4 maksimum”.
- Czas oceny na osobnika `qft_n27`, `K = 4` na RTX 5080: 0,093 µs (noc, sekcja 6.2) vs 0,097 µs (popołudnie, V3.1 z
  `v3.1/plots`); V3.0: 0,334 µs. Sekcja 6.2 podaje 0,33 -> 0,093; to zestawienie nocy z V3.0, różnica to zmienność sesji.
- `qft_n20`, ε = 0,02, 5080: 1/10 sukcesów (wartość `best_min` 668 w `aggregate.csv`) – zgodne.
- Kampania kontrolna (3.1): liczby z `results/m4/agg-eqpop/aggregate.csv`; średnie geometryczne S/E 0,472 / 1,003 (5070L, 11
  komórek) i 0,268 / 1,006 (3060, 9 komórek) przeliczone ze wszystkich komórek z określonym S; stosunek do wersji `agg-v2`
  dla 5080: 0,91 (6 z 11 komórek krótsza mediana). Uwaga: w poleceniu dla kampanii podano `qaoa_n16` ε 0,02/0,05 jako 1/10
  sukcesów – w danych 1/10 ma tylko `qft_n20` ε 0,02 (`qaoa_n16`: 6 / 5 / 2 sukcesy ε 0,02 oraz 7 / 5 / 3 ε 0,05 dla 5080 / 5070L / 3060).
- Pozostałe liczby (tabele 2–10, S/E, geometryczne średnie 0,33 / 0,52 / 1,49 / 1,32 / 2,67, E 1,31 / 1,18 / 1,18 / 0,95 / 1,61,
  liczby komórek E > 1, nachylenia log-log, przepustowość, VRAM, migracja, `ncu`) zgadzają się z CSV.
