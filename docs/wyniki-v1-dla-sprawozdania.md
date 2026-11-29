# Kampania TTT wersji V1 – materiał do sprawozdania

Ten dokument opisuje wyniki wersji V1 (iteracja II: równoległe operatory GA na CPU) i porównuje je z V0. Jest
napisany tak, żeby dało się go przenieść do sprawozdania:

- co zmieniono i jak mierzono;
- tabele i wykresy, jak je czytać, propozycje podpisów;
- gotowe akapity z wnioskami;
- zagrożenia trafności.

Diagnoza, która doprowadziła do V1: [profil-v0-dla-sprawozdania.md](profil-v0-dla-sprawozdania.md). Opis zmiany w
kodzie i szybki pomiar: [wyniki.md](wyniki.md), sekcja „Iteracja II – V1”. Komendy kampanii:
[kampania-iteracja-1.md](kampania-iteracja-1.md), punkt 11. Decyzje: [dziennik-decyzji.md](dziennik-decyzji.md).

## Najważniejsze w czterech zdaniach

1. Zrównoleglenie operatorów GA na CPU (OpenMP) zwiększyło przepustowość (oceny osobników na sekundę) pojedynczej
   RTX 5080 od **4,0× (qft_n20) do 10,7× (qaoa_n16)**, a całego klastra od 3,3× do 8,3×.
2. Mediana TTT spadła jeszcze bardziej, typowo **5–20×**. Wiele komórek, w których V0 nie osiągało progu w
   połowie przebiegów (mediana cenzurowana, „> 120 s”), w V1 ma medianę kilku sekund.
3. Zysk jest tym mniejszy, im dłuższy obwód. Dla krótkich obwodów QAOA dominowała praca CPU, więc zysk jest
   największy. Dla qft_n20 (380 CX) większą część generacji zajmuje już kernel GPU. To zgodne z prawem Amdahla i
   wskazuje wąskie gardło V1: **kernel oceny na GPU**. Profil `nsys` V1 to potwierdza: na RTX 5080 kernel zajmuje
   **58 %** czasu generacji (w V0: 7 %), a operatory CPU 35 % (w V0: 92 %).
4. Szybszy kod nie zmienia jakości rozwiązań. Najlepsze liczby SWAP są takie same jak w V0, a najtrudniejszy próg
   qft_n20 (ε = 2 %) nadal jest prawie nieosiągalny. To ograniczenie algorytmu (przedwczesna zbieżność, naiwny router), a nie
   wydajności.

## Co porównujemy (do sekcji 4 – „Wersja V1”)

Kampania V1 powtarza protokół kampanii V0 bez żadnej zmiany parametrów:

| Parametr | V0 i V1 |
|---|---|
| Konfiguracje | {5080}, {5080+3060}, {5080+5070}, {5080+5070+3060} |
| Instancje | qft_n12, qft_n20, qaoa_n16, qaoa_n24 |
| Powtórzenia | 10 na komórkę, ziarna 1–10 |
| Limit czasu | 120 s na przebieg |
| Progi TTT | T_ε = ⌈(1+ε)·B⌉ dla ε = 0,10 / 0,05 / 0,02, B z pilotażu V0 (`results/pilot/targets.csv`) |
| Populacje | 262 144 (RTX 5080), 131 072 (RTX 3060), 65 536 (RTX 5070 Laptop) |
| Migracja | `adaptiveB`, topologia „wszyscy do wszystkich” |

Różnice:

- **Kod:** pętla tworzenia potomków (selekcja → krzyżowanie → mutacja) działa równolegle w OpenMP. Każdy potomek ma
  własny generator liczb losowych (SplitMix64) z ziarnem wyliczonym z ziarna przebiegu, numeru generacji i indeksu
  potomka. Dzięki temu wynik nie zależy od liczby wątków (test `threads_independent`). Kernel GPU, router, kopie i
  MPI są takie same jak w V0.
- **Strumień liczb losowych** jest inny niż w V0. Ten sam numer ziarna nie daje więc w V1 tego samego przebiegu co
  w V0. Porównujemy rozkłady (mediana, odsetek sukcesów), a nie pojedyncze przebiegi.
- **Sesje:** V1 policzono w jednej nocnej sesji (2026-11-25 23:49 – 2026-11-26 02:25, ok. 2,6 h), V0 w dwóch
  (z przerwą i wymianą karty sieciowej laptopa).
- **Wątki:** rank 0 (AMG-NORTH) używał 32 wątków. Hosty zdalne używały wszystkich swoich wątków; `summary.json`
  zapisuje liczbę wątków tylko ranku 0.

## Poprawność (sekcja 4.2)

Wszystkie **160/160 przebiegów V1 przeszło walidację** (`validate-runs`: CheckMap, test strukturalny, globalny
wektor stanu 27 kubitów, fidelity ≥ 1−1e-8). Kolumny `validated` i `valid` w `results/v1/aggregate.csv` mają
wartość 10 w każdej komórce. Pusty `failed_runs.log` oznacza, że żaden przebieg nie wymagał powtórzenia. Testy
jednostkowe: 61 przeszło (pytest), w tym `threads_independent` (1 i 4 wątki dają identyczną populację).

## Tabele i wykresy

Wszystko powstaje z zapisanych wyników (w oknie uv, w katalogu repozytorium):

```powershell
uv run python -m qmap.experiments aggregate --runs results\runs-v1 --out results\v1
uv run python -m qmap.experiments plot --runs results\runs-v1 --out results\plots-v1 --convergence results\runs-v1\rtx5080+rtx5070+rtx3060\qft_n20\rep1
uv run python -m qmap.experiments compare
```

| Plik | Zawartość |
|---|---|
| `results/v1/aggregate.csv` | V1: odsetek sukcesów, mediana i kwartyle TTT (z cenzurowaniem), przepustowość, przyspieszenie, efektywność; ta sama struktura co `results/aggregate.csv` dla V0 |
| `results/v1/quality.csv` | V1: najlepszy wynik GA względem SABRE |
| `results/plots/compare_v0_v1.csv` | V0 i V1 obok siebie dla każdej komórki (konfiguracja × instancja × ε), `ttt_ratio` = mediana V0 / mediana V1, `throughput_ratio` = przepustowość V1 / V0 |
| `results/plots/compare_v0_v1_eps{0.10,0.05,0.02}.png` | wykres słupkowy V0 vs V1, jeden na próg |
| `results/plots-v1/ttt_ecdf_<instancja>_<eps>.png` | ECDF TTT dla V1 (ten sam format co dla V0 w `results/plots`) |
| `results/plots-v1/convergence_runs-v1_rtx5080+rtx5070+rtx3060_qft_n20_rep1.png` | zbieżność jednego przebiegu na 3 hostach (V1) |

### Tabela 1 – przepustowość V0 → V1 (sekcja 4.3)

Mln ocen/s, suma po rankach, w nawiasie stosunek V1/V0. Przepustowość jest właściwością konfiguracji i instancji,
a nie progu, więc jest jedna dla wszystkich ε.

| Konfiguracja | qft_n12 | qft_n20 | qaoa_n16 | qaoa_n24 |
|---|---:|---:|---:|---:|
| rtx5080 | 5,7 → 43,1 (**7,5×**) | 4,9 → 19,6 (**4,0×**) | 5,9 → 63,0 (**10,7×**) | 5,7 → 52,8 (**9,2×**) |
| rtx5080+rtx3060 | 8,4 → 54,7 (**6,5×**) | 7,0 → 24,9 (**3,6×**) | 8,4 → 77,8 (**9,3×**) | 8,1 → 64,3 (**8,0×**) |
| rtx5080+rtx5070 | 10,0 → 60,8 (**6,1×**) | 8,1 → 29,4 (**3,6×**) | 10,0 → 89,2 (**8,9×**) | 9,5 → 75,7 (**7,9×**) |
| rtx5080+rtx5070+rtx3060 | 12,5 → 73,8 (**5,9×**) | 10,3 → 34,0 (**3,3×**) | 12,5 → 103,7 (**8,3×**) | 12,2 → 87,5 (**7,2×**) |

Jak czytać:

- **Wiersz `rtx5080`** to czysty efekt zmiany kodu na jednej karcie: 4,0× (qft_n20) – 7,5× (qft_n12) – 9,2×
  (qaoa_n24) – 10,7× (qaoa_n16).
- **Kolejność instancji odpowiada długości obwodu.** Generacja V0 = operatory na CPU (stałe dla danej populacji) + ocena
  na GPU (rośnie z liczbą bramek CX). V1 skraca tylko pierwszy składnik. Im dłuższy obwód, tym większy udział
  kernela i tym mniejszy zysk. qaoa_n16 i qaoa_n24 mają po kilkadziesiąt CX i zysk ok. 10×. qft_n20 ma 380 CX i zysk 4×.
  To prawo Amdahla „na żywo”: część przyspieszona zmalała, więc niezmieniony kernel zaczął dominować.
- **W klastrze zysk jest mniejszy niż na samej RTX 5080** (np. qaoa_n16: 10,7× → 8,3×). PS04 (RTX 3060) i laptop
  mają słabsze CPU z mniejszą liczbą rdzeni, więc OpenMP przyspiesza je mniej. W szybkim pomiarze 50 generacji
  było to 4,0× (3060) i 4,2× (laptop) przy 7,0× na 5080.

**Konsekwencja dla heterogeniczności klastra:** V1 zwiększyło przewagę RTX 5080 nad pozostałymi węzłami. Udział
RTX 5080 w przepustowości klastra 3-hostowego wzrósł z ok. 47 % (V0, qaoa_n16: 5,9 z 12,5 mln/s) do ok. 61 %
(V1: 63,0 z 103,7 mln/s). Dołożenie dwóch słabszych węzłów zwiększało łączną przepustowość V0 o 2,1–2,2×, a w V1
już tylko o 1,65–1,73×. To dobry przykład do sekcji o heterogeniczności: optymalizacja oprogramowania może zmienić
„proporcje” klastra, bo różne węzły mają różne wąskie gardła.

### Tabela 2 – mediana TTT i odsetek sukcesów V0 → V1 (sekcja 4.3)

Mediana z cenzurowaniem: przebieg bez sukcesu liczy się jako +∞, więc gdy sukces ma mniej niż połowa przebiegów,
mediana jest nieokreślona („> 120 (cenz.)”). Kolumna V0/V1 = ile razy krótsza jest mediana w V1 (pusta, gdy któraś
mediana jest cenzurowana – wtedy porównanie niesie odsetek sukcesów).

**ε = 0,10 (próg najłatwiejszy)**

| Konfiguracja | Instancja | Próg | Sukcesy V0 | Sukcesy V1 | Mediana TTT V0 [s] | Mediana TTT V1 [s] | V0/V1 |
|---|---|---:|---:|---:|---:|---:|---:|
| rtx5080 | qft_n12 | 165 | 10/10 | 10/10 | 1,64 | 0,22 | 7,4 |
| rtx5080+rtx3060 | qft_n12 | 165 | 10/10 | 10/10 | 0,96 | 0,24 | 4,0 |
| rtx5080+rtx5070 | qft_n12 | 165 | 10/10 | 10/10 | 0,70 | 0,12 | 5,9 |
| rtx5080+rtx5070+rtx3060 | qft_n12 | 165 | 10/10 | 10/10 | 0,69 | 0,12 | 5,6 |
| rtx5080 | qft_n20 | 720 | 10/10 | 10/10 | 6,11 | 2,57 | 2,4 |
| rtx5080+rtx3060 | qft_n20 | 720 | 10/10 | 10/10 | 8,06 | 1,13 | 7,1 |
| rtx5080+rtx5070 | qft_n20 | 720 | 10/10 | 10/10 | 2,35 | 1,04 | 2,2 |
| rtx5080+rtx5070+rtx3060 | qft_n20 | 720 | 10/10 | 10/10 | 2,46 | 0,68 | 3,6 |
| rtx5080 | qaoa_n16 | 30 | 8/10 | 8/10 | 51,6 | 5,50 | 9,4 |
| rtx5080+rtx3060 | qaoa_n16 | 30 | 7/10 | 10/10 | 58,5 | 2,82 | 20,7 |
| rtx5080+rtx5070 | qaoa_n16 | 30 | 4/10 | 10/10 | > 120 (cenz.) | 1,65 | – |
| rtx5080+rtx5070+rtx3060 | qaoa_n16 | 30 | 6/10 | 9/10 | 13,3 | 1,17 | 11,4 |
| rtx5080 | qaoa_n24 | 57 | 7/10 | 10/10 | 67,0 | 6,41 | 10,5 |
| rtx5080+rtx3060 | qaoa_n24 | 57 | 9/10 | 10/10 | 46,8 | 4,48 | 10,4 |
| rtx5080+rtx5070 | qaoa_n24 | 57 | 8/10 | 10/10 | 43,4 | 2,29 | 19,0 |
| rtx5080+rtx5070+rtx3060 | qaoa_n24 | 57 | 7/10 | 9/10 | 24,1 | 2,60 | 9,3 |

**ε = 0,05**

| Konfiguracja | Instancja | Próg | Sukcesy V0 | Sukcesy V1 | Mediana TTT V0 [s] | Mediana TTT V1 [s] | V0/V1 |
|---|---|---:|---:|---:|---:|---:|---:|
| rtx5080 | qft_n12 | 158 | 9/10 | 10/10 | 14,6 | 1,07 | 13,7 |
| rtx5080+rtx3060 | qft_n12 | 158 | 10/10 | 10/10 | 4,40 | 1,00 | 4,4 |
| rtx5080+rtx5070 | qft_n12 | 158 | 10/10 | 10/10 | 2,93 | 0,84 | 3,5 |
| rtx5080+rtx5070+rtx3060 | qft_n12 | 158 | 10/10 | 10/10 | 5,10 | 0,59 | 8,6 |
| rtx5080 | qft_n20 | 687 | 5/10 | 7/10 | 94,4 | 35,0 | 2,7 |
| rtx5080+rtx3060 | qft_n20 | 687 | 6/10 | 7/10 | 73,3 | 42,4 | 1,7 |
| rtx5080+rtx5070 | qft_n20 | 687 | 5/10 | 9/10 | 73,6 | 7,69 | 9,6 |
| rtx5080+rtx5070+rtx3060 | qft_n20 | 687 | 9/10 | 8/10 | 28,4 | 9,52 | 3,0 |
| rtx5080 | qaoa_n16 | 29 | 8/10 | 8/10 | 58,7 | 7,42 | 7,9 |
| rtx5080+rtx3060 | qaoa_n16 | 29 | 5/10 | 9/10 | 63,3 | 3,88 | 16,3 |
| rtx5080+rtx5070 | qaoa_n16 | 29 | 3/10 | 9/10 | > 120 (cenz.) | 2,35 | – |
| rtx5080+rtx5070+rtx3060 | qaoa_n16 | 29 | 4/10 | 9/10 | > 120 (cenz.) | 1,52 | – |
| rtx5080 | qaoa_n24 | 54 | 4/10 | 8/10 | > 120 (cenz.) | 10,7 | – |
| rtx5080+rtx3060 | qaoa_n24 | 54 | 2/10 | 9/10 | > 120 (cenz.) | 8,12 | – |
| rtx5080+rtx5070 | qaoa_n24 | 54 | 5/10 | 9/10 | 102,3 | 4,57 | 22,4 |
| rtx5080+rtx5070+rtx3060 | qaoa_n24 | 54 | 5/10 | 8/10 | 102,3 | 3,94 | 26,0 |

**ε = 0,02 (próg najtrudniejszy)**

| Konfiguracja | Instancja | Próg | Sukcesy V0 | Sukcesy V1 | Mediana TTT V0 [s] | Mediana TTT V1 [s] | V0/V1 |
|---|---|---:|---:|---:|---:|---:|---:|
| rtx5080 | qft_n12 | 153 | 8/10 | 9/10 | 35,4 | 4,42 | 8,0 |
| rtx5080+rtx3060 | qft_n12 | 153 | 8/10 | 8/10 | 14,8 | 7,88 | 1,9 |
| rtx5080+rtx5070 | qft_n12 | 153 | 9/10 | 10/10 | 20,0 | 3,99 | 5,0 |
| rtx5080+rtx5070+rtx3060 | qft_n12 | 153 | 7/10 | 9/10 | 22,9 | 3,17 | 7,2 |
| rtx5080 | qft_n20 | 668 | 0/10 | 0/10 | > 120 (cenz.) | > 120 (cenz.) | – |
| rtx5080+rtx3060 | qft_n20 | 668 | 2/10 | 0/10 | > 120 (cenz.) | > 120 (cenz.) | – |
| rtx5080+rtx5070 | qft_n20 | 668 | 0/10 | 1/10 | > 120 (cenz.) | > 120 (cenz.) | – |
| rtx5080+rtx5070+rtx3060 | qft_n20 | 668 | 1/10 | 0/10 | > 120 (cenz.) | > 120 (cenz.) | – |
| rtx5080 | qaoa_n16 | 28 | 7/10 | 5/10 | 63,3 | 36,5 | 1,7 |
| rtx5080+rtx3060 | qaoa_n16 | 28 | 5/10 | 5/10 | 118,9 | 8,12 | 14,6 |
| rtx5080+rtx5070 | qaoa_n16 | 28 | 2/10 | 8/10 | > 120 (cenz.) | 2,82 | – |
| rtx5080+rtx5070+rtx3060 | qaoa_n16 | 28 | 3/10 | 7/10 | > 120 (cenz.) | 3,19 | – |
| rtx5080 | qaoa_n24 | 53 | 3/10 | 6/10 | > 120 (cenz.) | 10,7 | – |
| rtx5080+rtx3060 | qaoa_n24 | 53 | 2/10 | 8/10 | > 120 (cenz.) | 8,48 | – |
| rtx5080+rtx5070 | qaoa_n24 | 53 | 4/10 | 9/10 | > 120 (cenz.) | 6,18 | – |
| rtx5080+rtx5070+rtx3060 | qaoa_n24 | 53 | 2/10 | 7/10 | > 120 (cenz.) | 4,32 | – |

Jak czytać:

- **Stosunek mediany TTT bywa większy od stosunku przepustowości** (np. rtx5080+rtx5070, qaoa_n24, ε 0,10:
  przepustowość 7,9×, mediana 19×). TTT nie jest proporcjonalne do liczby ocen. Rozkład TTT w V0 jest dwumodalny:
  przebieg albo trafia szybko, albo utyka. Gdy generacja jest kilka razy krótsza, w tym samym czasie mija więcej
  generacji, więcej migracji i więcej „prób ucieczki” z lokalnego minimum. Część przebiegów, które w V0 utknęły do
  limitu 120 s, w V1 kończy się sukcesem. To przesuwa medianę bardziej niż samo przyspieszenie.
- **Najwięcej zyskują komórki, które w V0 były cenzurowane:** qaoa_n16 na {5080+5070} 2–4/10 → 8–10/10; qaoa_n24
  przy ε 0,02 na wszystkich konfiguracjach 2–4/10 → 6–9/10.
- **Wyjątki, które trzeba uczciwie pokazać:**
  - qft_n20 przy ε 0,02: 0–2/10 w V0 i 0–1/10 w V1. Próg 668 SWAP leży poniżej tego, co ten GA z naiwnym routerem
    osiąga w 120 s. Najlepsze wyniki V1 to 666–675.
  - rtx5080, qaoa_n16, ε 0,02: 7/10 → 5/10. Przy n = 10 to różnica w granicach szumu (test Fishera p ≈ 0,65).
    Wyjaśnienie spójne z resztą danych: pojedyncza wyspa bez migracji utyka w lokalnym minimum tak samo w V0 jak w
    V1, tylko w V1 utyka szybciej.
  - qft_n12 przy ε 0,02 na {5080+3060}: mediana 7,9 s jest gorsza niż na samej 5080 (4,4 s). Przy TTT rzędu 1 s
    narzut startu MPI i migracji staje się porównywalny z samym obliczeniem.

### Tabela 3 – przyspieszenie i efektywność V1 (sekcja 5)

Przyspieszenie = mediana TTT na {5080} / mediana TTT na konfiguracji. Efektywność = przyspieszenie / (przepustowość
konfiguracji / przepustowość {5080}), czyli definicja efektywności heterogenicznej Alby
([protokol-eksperymentow.md](protokol-eksperymentow.md)). W komórce:
przyspieszenie / efektywność; „–” oznacza cenzurowaną medianę.

| Instancja | ε | rtx5080+rtx3060 | rtx5080+rtx5070 | rtx5080+rtx5070+rtx3060 |
|---|---|---:|---:|---:|
| qft_n12 | 0.10 | 0,92 / 0,73 | 1,85 / 1,31 | 1,79 / 1,04 |
| qft_n12 | 0.05 | 1,06 / 0,83 | 1,27 / 0,90 | 1,80 / 1,05 |
| qft_n12 | 0.02 | 0,56 / 0,44 | 1,11 / 0,78 | 1,39 / 0,81 |
| qft_n20 | 0.10 | 2,28 / 1,80 | 2,46 / 1,64 | 3,76 / 2,17 |
| qft_n20 | 0.05 | 0,83 / 0,65 | 4,55 / 3,03 | 3,68 / 2,12 |
| qft_n20 | 0.02 | – | – | – |
| qaoa_n16 | 0.10 | 1,95 / 1,58 | 3,33 / 2,35 | 4,72 / 2,87 |
| qaoa_n16 | 0.05 | 1,92 / 1,55 | 3,16 / 2,23 | 4,87 / 2,96 |
| qaoa_n16 | 0.02 | 4,50 / 3,65 | 12,94 / 9,14 | 11,44 / 6,95 |
| qaoa_n24 | 0.10 | 1,43 / 1,17 | 2,80 / 1,95 | 2,46 / 1,49 |
| qaoa_n24 | 0.05 | 1,31 / 1,08 | 2,33 / 1,63 | 2,71 / 1,63 |
| qaoa_n24 | 0.02 | 1,26 / 1,03 | 1,73 / 1,20 | 2,47 / 1,49 |

Jak czytać:

- Efektywność > 1 oznacza, że klaster osiąga cel szybciej, niż wynikałoby z samej sumy mocy obliczeniowej. Dla
  wyspowego GA jest to możliwe i znane z literatury (Alba): kilka wysp z migracją utrzymuje większą różnorodność
  niż jedna duża populacja. Dlatego więcej wysp to nie tylko „więcej ocen na sekundę”, ale też lepsze przeszukiwanie.
- **Ostrożnie z największymi wartościami** (qaoa_n16 przy ε 0,02: 11–13×, efektywność 7–9). Mianownik to mediana
  na {5080} = 36,5 s przy 5/10 sukcesów, czyli wartość na samej granicy cenzurowania. Jeden przebieg więcej lub
  mniej zmienia ją o rząd wielkości. Do tekstu lepiej wziąć ε 0,05 i 0,10, gdzie mediany bazowe są stabilne.
- Przyspieszenia < 1 (qft_n12 na {5080+3060}) dotyczą przebiegów trwających ułamki sekundy, gdzie dominuje stały
  narzut startu i komunikacji.
- Porównanie z V0: tabela przyspieszeń V0 jest w [wyniki.md](wyniki.md) („kampania TTT V0”). Wartości nie są
  wprost porównywalne, bo w V1 zmieniły się proporcje przepustowości węzłów (tabela 1).

### `compare_v0_v1_eps*.png` – wykres główny porównania (sekcja 4.3)

Jeden rysunek na próg ε, cztery panele (instancje), w każdym 4 pary słupków (konfiguracje): szary = V0, niebieski = V1.

- Oś Y: mediana TTT w sekundach, **skala logarytmiczna**. Słupek o połowę niższy na wykresie to wartość
  kilkukrotnie mniejsza, a nie dwukrotnie.
- Etykieta nad słupkiem: odsetek przebiegów, które osiągnęły próg.
- Słupek zakreskowany, bez wypełnienia, sięgający 120 s: mediana cenzurowana (sukces w mniej niż połowie
  przebiegów). To nie jest zmierzony czas, tylko dolne ograniczenie.
- Brak słupka (np. qft_n20 przy ε 0,02): mediany nie ma w żadnej wersji.

Propozycja do tekstu: `compare_v0_v1_eps0.05.png` (najczytelniejszy: widać zarówno skrócenie median, jak i
zniknięcie cenzurowania dla qaoa). Pozostałe dwa progi do załącznika.

Podpis (propozycja): *Mediana czasu do osiągnięcia progu (TTT, skala logarytmiczna) dla wersji V0 (szare) i V1
(niebieskie) przy progu ε = 5 %, dla czterech instancji i czterech konfiguracji klastra; 10 przebiegów na słupek.
Etykiety: odsetek przebiegów, które osiągnęły próg. Słupki zakreskowane: mniej niż połowa przebiegów osiągnęła próg
w limicie 120 s (mediana cenzurowana).*

### `plots-v1/ttt_ecdf_*.png` – rozkład TTT V1 (sekcja 4.3 lub załącznik)

Ten sam typ wykresu co dla V0: dla każdej konfiguracji krzywa „jaki odsetek przebiegów osiągnął próg do czasu t”.
Krzywa wyżej i bardziej w lewo = lepiej. Prawy koniec krzywej poniżej 1 oznacza przebiegi bez sukcesu. W porównaniu
z odpowiednim wykresem V0 (`results/plots/ttt_ecdf_*.png`) najlepiej położyć obok siebie tę samą instancję i ε,
np. qaoa_n24 przy ε 0,02.

Podpis (propozycja): *Dystrybuanta empiryczna TTT wersji V1 dla qaoa_n24 przy ε = 2 % (10 przebiegów na
konfigurację). Krzywa, która nie dochodzi do 1, oznacza przebiegi bez sukcesu w limicie 120 s.*

### `plots-v1/convergence_*.png` – zbieżność (opcjonalnie)

Najlepszy wynik każdej wyspy w funkcji czasu dla jednego przebiegu na 3 hostach (qft_n20, ziarno 1). W porównaniu z
tym samym wykresem dla V0 widać, że krzywe są „ściśnięte” w czasie. Kształt (szybki spadek, potem plateau) jest
taki sam, bo algorytm się nie zmienił.

### Profil `nsys` V1 – podział czasu generacji (sekcja 4.3 i tabela V→V+1)

Ten sam pomiar co dla V0 ([profil-v0-dla-sprawozdania.md](profil-v0-dla-sprawozdania.md)): qft_n12, populacja
262 144, 50 generacji na każdej karcie osobno oraz 20 s na 3 hostach (populacje jak w kampanii). Raporty są w
`results/prof-v1`, wykresy w `results/plots-v1`:

| Plik | Zawartość | Odpowiednik V0 |
|---|---|---|
| `plots-v1/prof_breakdown.png` + `.csv` | średni czas generacji podzielony na fazy (NVTX) | `plots/prof_breakdown.png` |
| `plots-v1/prof_timeline.png` | oś czasu kilku generacji na RTX 5080 | `plots/prof_timeline.png` |
| `plots-v1/prof_3hosts.png` | przebieg na 3 hostach | `plots/prof_3hosts.png` |
| `prof-v1/stats_*.csv` | zestawienia `nsys stats` (kernele, API CUDA, zakresy NVTX) | `prof/stats_*.csv` |

Profilu Nsight Compute dla V1 nie robiliśmy: kod kernela się nie zmienił, więc `prof_ncu.png` i zrzuty z
`results/figures` (V0) opisują także kernel V1.

**Tabela 4 – średni czas generacji [ms], pojedyncza karta, qft_n12, populacja 262 144**

| Węzeł | Wersja | Generacja | Operatory GA (CPU) | Kernel oceny (GPU) | Kopie H2D + D2H | Udział operatorów |
|---|---|---:|---:|---:|---:|---:|
| RTX 5080 (AMG-NORTH) | V0 | 48,3 | 44,2 | 3,5 | 0,6 | 92 % |
| RTX 5080 (AMG-NORTH) | V1 | **9,2** | 3,2 | **5,3** | 0,7 | **35 %** |
| RTX 3060 (PS04) | V0 | 94,7 | 83,3 | 10,3 | 1,1 | 88 % |
| RTX 3060 (PS04) | V1 | 24,0 | 12,8 | 9,9 | 1,4 | 53 % |
| RTX 5070 Laptop | V0 | 58,0 | 49,2 | 7,5 | 1,3 | 85 % |
| RTX 5070 Laptop | V1 | 29,6* | 6,0 | 22,8* | 0,8 | 20 %* |

\* Średnia zafałszowana rozgrzewaniem karty laptopa (opis niżej). W stanie ustalonym kernel trwa 5,3 ms, generacja
ok. 12 ms, a udział operatorów ok. 50 %.

**Tabela 5 – przebieg 20 s na 3 hostach (qft_n12, populacje z kampanii)**

| Rank | Karta (populacja) | Generacje V0 → V1 | Generacja [ms] V0 → V1 | Udział operatorów V0 → V1 |
|---|---|---:|---:|---:|
| 0 | RTX 5080 (262 144) | 454 → 2624 (5,8×) | 44,1 → 7,6 | 90 % → 39 % |
| 1 | RTX 3060 (131 072) | 371 → 1721 (4,6×) | 54,0 → 11,6 | 72 % → 53 % |
| 2 | RTX 5070 Laptop (65 536) | 1402 → 6043 (4,3×) | 14,3 → 3,3 | 81 % → 43 % |

Jak czytać:

- **Na RTX 5080 wąskim gardłem jest teraz kernel.** Generacja skróciła się 5,3× (48,3 → 9,2 ms). Operatory
  spadły z 44,2 do 3,2 ms i zajmują 35 % generacji, kernel 58 %, kopie 7 %. Hipoteza z kampanii TTT (zysk maleje,
  bo dominuje niezmieniony kernel) jest potwierdzona pomiarem.
- **Na PS04 (RTX 3060) operatory nadal zajmują ponad połowę generacji** (12,8 z 24,0 ms). Procesor PS04 jest
  słabszy niż w AMG-NORTH, więc po zrównolegleniu operatory trwają tam 4× dłużej (12,8 vs 3,2 ms). Różne węzły
  klastra mają więc po V1 różne wąskie gardła: AMG-NORTH i laptop – GPU, PS04 – nadal CPU. To ten sam efekt, który
  w kampanii zmniejszył udział słabszych węzłów w przepustowości klastra (47 % → 61 % dla RTX 5080).
- **Laptop: rozgrzewanie karty.** Pierwsze 15 wywołań kernela na RTX 5070 Laptop trwa ok. 62 ms, następne 5,3 ms
  (tak samo jak w V0). Karta zaczyna w stanie niskiego poboru mocy i potrzebuje ok. 1 s, żeby podnieść zegary. W V0
  ta sekunda obejmowała 2 generacje, w V1 (krótsze generacje) – 15 z 51, stąd zawyżona średnia. W przebiegach
  kampanii (120 s) i w przebiegu 3-hostowym (20 s) to pomijalne. Tabela 5 pokazuje laptop w stanie ustalonym:
  kernel 50 %, operatory 43 %.
- **Kernel na RTX 5080 jest w V1 wolniejszy, choć kod się nie zmienił:** mediana 2,9 ms (V0, rozrzut 2,8–3,2 ms
  w stanie ustalonym) wobec 4,9 ms (V1, rozrzut 3,2–6,2 ms). Populacje są porównywalne (średnie przystosowanie w
  50. generacji 283,5 w obu wersjach), a na RTX 3060 i laptopie czas kernela się nie zmienił. Przyczyny nie
  ustaliliśmy. Hipoteza: inny przebieg zegara GPU, gdy karta jest zajęta przez 58 % czasu zamiast 7 %. Profil nie
  zawiera logu `nvidia-smi`, więc sprawdzimy to w pomiarze V2. W tekście warto to uczciwie zaznaczyć jako obserwację.
- **Ile może dać V2 (Amdahl, RTX 5080, qft_n12):** nawet gdyby kernel trwał 0 ms, generacja skróciłaby się z 9,2
  do ok. 3,9 ms, czyli co najwyżej 2,4×. Kernel 2× szybszy daje ok. 1,4×. Dla dłuższych obwodów (qft_n20) udział
  kernela jest większy, więc zysk z V2 też. Po V2 kolejnymi kandydatami są operatory (3,2 ms) i kopie (0,7 ms),
  czyli populacja w całości na GPU.

**Proponowany podpis (`prof_breakdown.png` V1, najlepiej obok wykresu V0):** „Podział czasu generacji na fazy
(Nsight Systems, zakresy NVTX, qft_n12, populacja 262 144), wersja V1. Po zrównolegleniu operatorów GA na CPU
dominującą częścią generacji na RTX 5080 jest kernel oceny na GPU (58 %); na RTX 3060 (słabszy procesor PS04)
operatory nadal zajmują ponad połowę czasu.”

**Proponowany podpis (`prof_timeline.png` V1):** „Oś czasu kilku generacji wersji V1 na RTX 5080. W porównaniu z V0
przerwy między wywołaniami kernela (praca CPU) skróciły się z ok. 44 ms do ok. 3 ms; GPU pracuje przez większą
część generacji.”

**Proponowany podpis (`prof_3hosts.png` V1):** „Przebieg 20 s na trzech komputerach, wersja V1. W tym samym czasie
wyspy wykonują 4,3–5,8× więcej generacji niż w V0.”

### Jakość względem SABRE (sekcja 4.3, jedno zdanie)

| Instancja | GA V0 | GA V1 | SABRE min | GA V1 / SABRE |
|---|---:|---:|---:|---:|
| qft_n12 | 150 | 150 | 51 | 2,94 |
| qft_n20 | 668 | 666 | 170 | 3,92 |
| qaoa_n16 | 26 | 27 | 19 | 1,42 |
| qaoa_n24 | 51 | 50 | 35 | 1,43 |

Najlepszy wynik GA na instancję (minimum ze 40 przebiegów kampanii). Różnice 1–2 SWAP między V0 a V1 mieszczą się
w rozrzucie między przebiegami. V1 przyspiesza dojście do tej samej jakości, a nie zmienia jej. Luka względem SABRE
wynika z routera (ADR 0007) i jest celem przyszłej iteracji algorytmicznej (router z lookahead).

## Wniosek do sekcji 4 (gotowy akapit do przeredagowania)

> Profil wersji V0 wskazał jednowątkowe operatory algorytmu genetycznego na CPU jako wąskie gardło (85–92 % czasu
> generacji). W wersji V1 pętlę tworzenia potomków zrównoleglono w OpenMP, a każdy potomek otrzymał własny generator
> liczb losowych, dzięki czemu wynik nie zależy od liczby wątków. Kampania TTT V1, przeprowadzona według tego samego
> protokołu co dla V0 (160 przebiegów, wszystkie poprawne w walidacji wektorem stanu), pokazała wzrost
> przepustowości pojedynczej karty RTX 5080 od 4,0× (qft_n20) do 10,7× (qaoa_n16) oraz spadek mediany TTT typowo
> 5–20×. Wiele konfiguracji, w których V0 osiągało próg w mniej niż połowie przebiegów, w V1 osiąga go w 80–100 %
> przebiegów w czasie kilku sekund. Zależność zysku od długości obwodu jest zgodna z prawem Amdahla: im więcej
> bramek CX, tym większy udział niezmienionego kernela oceny na GPU i tym mniejsze przyspieszenie. Zrównoleglenie
> zwiększyło też różnicę między węzłami, ponieważ słabsze procesory PS04 i laptopa zyskują mniej niż AMG-NORTH.
> Udział RTX 5080 w przepustowości klastra wzrósł z 47 % do 61 %. Jakość rozwiązań (najlepsza liczba SWAP)
> pozostała bez zmian, a najtrudniejszy próg dla qft_n20 nadal jest prawie nieosiągalny, co wskazuje na
> algorytmiczne, a nie wydajnościowe ograniczenie. **Wniosek:** w wersji V1 ocena na GPU staje się dominującą
> częścią generacji. Następna iteracja wydajnościowa dotyczy kernela, przede wszystkim zapisów pamięci lokalnej
> `l2p`/`p2l`, które według profilu Nsight Compute V0 generują 89 % ruchu L2. Profil Nsight Systems wersji V1 to
> potwierdza: na RTX 5080 kernel zajmuje 58 % czasu generacji (w V0 7 %), a operatory CPU 35 % (w V0 92 %). Na
> słabszym procesorze węzła z RTX 3060 operatory nadal zajmują ponad połowę generacji, więc po V1 węzły klastra
> mają różne wąskie gardła.

Do rejestru ADR / tabeli V→V+1 (sekcja 6):

| Wersja | Ograniczenie | Decyzja | Dowód |
|---|---|---|---|
| V0 → V1 | operatory GA na CPU: 85–92 % czasu generacji | zrównoleglenie operatorów (OpenMP, RNG na potomka) | `prof_breakdown.png` (V0); tabela 1 i `compare_v0_v1_eps0.05.png` (V1) |
| V1 → V2 | kernel oceny na GPU: 58 % czasu generacji RTX 5080; zapisy pamięci lokalnej, ograniczenie L2 | usunąć zapisy `l2p`/`p2l` do pamięci lokalnej, potem pamięć `__constant__`/współdzielona dla tablic | `plots-v1/prof_breakdown.png` (V1), `prof_ncu.png` (V0) |

## Zagrożenia trafności (sekcja 4 lub 2.6)

- **Inny strumień liczb losowych niż w V0.** Ziarna 1–10 dają w V1 inne przebiegi niż w V0. Porównanie jest
  porównaniem rozkładów, a nie par przebiegów. Część różnicy w odsetku sukcesów może wynikać z losowości, a nie ze
  zmiany szybkości.
- **n = 10 na komórkę.** Różnica odsetka sukcesów o 1–3 przebiegi nie jest istotna statystycznie (np. 7/10 vs 5/10:
  test Fishera p ≈ 0,65). Pewne są duże zmiany: 2/10 → 8/10 i więcej, oraz wszystkie zmiany przepustowości (mierzone
  z milionów ocen).
- **Różne sesje.** V0 policzono w dwóch sesjach 22–24.11 (z wymianą karty sieciowej laptopa i różną wydajnością
  laptopa między sesjami), V1 w jednej sesji w nocy 25/26.11. Stan laptopa (zasilanie, inne procesy) mógł się różnić.
  Wiersz `rtx5080`, który nie zależy od laptopa ani sieci, daje ten sam obraz co reszta tabeli.
- **Brak logu `nvidia-smi` z kampanii V1.** Zegarów i dławienia GPU w czasie kampanii nie rejestrowano. Ma to
  znaczenie, bo w profilu V1 kernel na RTX 5080 trwał dłużej niż w V0 (4,9 vs 2,9 ms) bez zmiany kodu.
- **Profil to jeden przebieg jednej instancji** (qft_n12). Udziały faz dla innych instancji wynikają z tabeli 1
  (Amdahl), a nie z osobnego profilu.
- **Progi z pilotażu V0.** Te same progi w obu wersjach umożliwiają bezpośrednie porównanie. Najostrzejszy próg
  qft_n20 jest jednak dla obu wersji prawie nieosiągalny, więc ta komórka nie mówi nic o różnicy między wersjami.
- **Przepustowość z logów ranków zdalnych**, skopiowanych na AMG-NORTH skryptem `collect-results.ps1`. Bez nich
  przepustowość i efektywność konfiguracji wielohostowych byłyby nieokreślone.

## Przygotowanie archiwum

Jedno archiwum z całym materiałem iteracji I (V0) i II (V1): [pakiet-dla-sprawozdania.md](pakiet-dla-sprawozdania.md).
