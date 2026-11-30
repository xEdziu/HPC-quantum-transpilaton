# Kampania TTT i profil wersji V2 – materiał do sprawozdania

Ten dokument opisuje wersję V2 (iteracja III: kernel oceny w pamięci współdzielonej), porównuje ją z V1 (i
skumulowanie z V0) oraz uzasadnia zakończenie optymalizacji wydajnościowej. Układ jest taki sam jak w
[wyniki-v1-dla-sprawozdania.md](wyniki-v1-dla-sprawozdania.md):

- co zmieniono i jak mierzono;
- profil (Nsight Compute i Nsight Systems) przed i po zmianie;
- tabele i wykresy kampanii TTT, propozycje podpisów;
- gotowe akapity z wnioskami;
- uzasadnienie końca optymalizacji;
- zagrożenia trafności.

Opis zmiany w kodzie i pierwszy pomiar: [wyniki.md](wyniki.md), sekcja „Iteracja III – V2”. Decyzje:
[dziennik-decyzji.md](dziennik-decyzji.md).

## Najważniejsze w pięciu zdaniach

1. Profil V1 wskazał kernel oceny na GPU jako wąskie gardło (58 % czasu generacji na RTX 5080), a Nsight Compute
   pokazał, że kernel jest ograniczony przez L2: 89 % ruchu L2 to zapisy tablic `l2p`/`p2l` do pamięci lokalnej.
2. V2 przenosi tablice routera (`dist`, `next_hop`, lista par CX) oraz `l2p`/`p2l` każdego wątku do pamięci
   współdzielonej. Algorytm się nie zmienił: wyniki GA są bit w bit takie same jak w V1 (test GPU = CPU, ten sam
   najlepszy wynik i średnie przystosowanie w profilu).
3. Kernel przyspieszył **6,4× względem V0** (2,9 → 0,45 ms, RTX 5080, qft_n12). Ruch do L2 praktycznie zniknął
   (91,8 % → 0,7 % SOL), dostępy do pamięci lokalnej spadły do zera, a IPC wzrosło 4,7× (0,31 → 1,48).
4. W kampanii TTT przepustowość wzrosła od **1,13× (qaoa_n16) do 2,75× (qft_n20)**, tym bardziej, im dłuższy obwód.
   To odwrotność V1 (prawo Amdahla: teraz przyspieszyliśmy tę część, która rośnie z liczbą bramek). Mediana TTT
   spadła w 34 z 44 porównywalnych komórek (mediana stosunku 1,41×), dla qft_n20 typowo 2,6×. Łącznie V0 → V2:
   **8,4–12,4× przepustowości**.
5. Po V2 kernel zajmuje tylko 17 % generacji na RTX 5080 i pracuje na 90 % możliwości SM (ograniczenie przez
   pamięć współdzieloną). Dominują znów operatory GA na CPU (69 %), a jakość rozwiązań względem SABRE od V0 się nie
   zmieniła. Kończymy optymalizację wydajnościową (uzasadnienie niżej).

## Co porównujemy (do sekcji 4 – „Wersja V2”)

Kampania V2 powtarza protokół kampanii V0 i V1 bez żadnej zmiany parametrów (konfiguracje, instancje, 10
powtórzeń z ziarnami 1–10, limit 120 s, progi z pilotażu V0, populacje 262 144 / 131 072 / 65 536, migracja
`adaptiveB` / „wszyscy do wszystkich”). Tabela parametrów: [wyniki-v1-dla-sprawozdania.md](wyniki-v1-dla-sprawozdania.md),
sekcja „Co porównujemy”.

Różnice względem V1:

- **Kod:** tylko kernel oceny (`cpp/src/gpu_fitness.cu`) i szablon funkcji routera (`cpp/include/qmap/router.hpp`).
  - Blok wątków (256) na początku kopiuje wspólnie `dist` i `next_hop` (27 × 27 B każda) oraz listę par CX do pamięci
    współdzielonej, potem `__syncthreads()`.
  - Tablice `l2p` i `p2l` każdego wątku też leżą w pamięci współdzielonej, w układzie „kolumnowym”: wpis `i` wątku
    `t` jest w wierszu `i`, kolumnie `t`. Sąsiednie wątki czytają sąsiednie bajty, a wiersze mają 256 + 4 B, żeby
    ograniczyć konflikty banków.
  - Router `route()` jest szablonem sparametryzowanym typem tablicy mapowania: na CPU to zwykły wskaźnik, na GPU
    „widok” z krokiem 260 B. Jest więc dalej **jedna** implementacja algorytmu dla CPU i GPU (ADR 0007).
  - Pamięć współdzielona ograniczona jest do 48 KiB na blok. Konstruktor sprawdza rozmiar i zgłasza błąd dla zbyt
    długiego obwodu (nowy test `too_long_circuit_throws`). Najdłuższa instancja kampanii (qft_n20, 380 par CX)
    potrzebuje ok. 16 KiB.
- **Strumień liczb losowych:** taki sam jak w V1 (operatory GA się nie zmieniły). Przy tym samym ziarnie pierwsze
  generacje są więc identyczne; przebiegi rozchodzą się później, bo migracja i warunek stopu zależą od czasu.
- **Sesja:** jedna sesja 30.11, 07:31–11:41 (ok. 4,2 h, AMG-NORTH). Pierwsza próba startu skryptu zakończyła się
  natychmiast (`mpiexec` zwrócił −1 dla wszystkich 45 rozpoczętych przebiegów w ciągu 2 s, bez uruchomienia
  programu); skrypt jest wznawialny, więc kolejny start policzył wszystkie 160 przebiegów od początku.

## Poprawność (sekcja 4.2)

- **160/160 przebiegów V2 przeszło walidację** (`validate-runs`: CheckMap, test strukturalny, globalny wektor stanu
  27 kubitów, fidelity ≥ 1−1e-8). Kolumny `validated` i `valid` w `results/v2/aggregate.csv` mają wartość 10 w każdej
  komórce.
- Testy: ctest 4/4 (w tym GPU = CPU dla 10 000 losowych permutacji na każdej instancji i nowy test limitu pamięci
  współdzielonej), pytest 61/61. Na wszystkich trzech hostach zbudowano i przetestowano ten sam commit (`dc4cb49`).
- Profil 50 generacji (qft_n12, ziarno 1) daje w V2 ten sam najlepszy wynik i to samo średnie przystosowanie co w
  V1 (165 i 283,50). Zmienił się sposób liczenia oceny, nie jej wartość.

## Profil Nsight Compute kernela – V0/V1 → V2 (sekcja 4.3)

Kernel V1 był identyczny z V0, więc kolumna „V0/V1” to raport `results/prof/ncu_AMG-NORTH.ncu-rep` (V0). V2:
`results/prof-v2/ncu_AMG-NORTH.ncu-rep`. Ta sama instancja (qft_n12), populacja 262 144 (1024 bloki × 256 wątków),
RTX 5080, `ncu --set full`. Zestawienia: `results/plots/prof_ncu.csv` (V0) i `results/plots-v2/prof_ncu.csv` (V2);
wykresy `prof_ncu.png` w tych samych katalogach.

**Tabela 6 – kernel oceny w Nsight Compute, RTX 5080, qft_n12**

| Metryka | V0/V1 | V2 | Komentarz |
|---|---:|---:|---|
| Czas kernela (ncu, zegary ustalone) | 3,50 ms | **0,56 ms** | 6,3× |
| SM throughput (SOL) | 14,6 % | **90,2 %** | SM prawie w pełni zajęte |
| L1 / pamięć współdzielona (SOL) | 62,2 % | 96,5 % | nowe ograniczenie: potok pamięci współdzielonej |
| L2 (SOL) | **91,8 %** | 0,7 % | stare ograniczenie zniknęło |
| DRAM (SOL) | 1,3 % | 2,5 % | |
| Instrukcje load / store pamięci lokalnej | 16,5 mln / 19,5 mln | **0 / 0** | `l2p`/`p2l` już nie w pamięci lokalnej |
| Instrukcje load pamięci globalnej | 13,0 mln | 0,15 mln | tylko kopiowanie tablic do pamięci współdzielonej |
| Instrukcje load pamięci współdzielonej | 0 | 28,4 mln | |
| Zapisy L1 → L2 (sektory) | 143,9 mln | 0,03 mln | ok. 4,6 GB → 1 MB na wywołanie |
| Wszystkie instrukcje | 202,7 mln | 148,9 mln | −27 % (mniej obliczeń adresów pamięci lokalnej) |
| IPC (instrukcje / cykl na SM) | 0,31 | **1,48** | 4,7× |
| Issue active | 7,9 % | 37,2 % | |
| Rejestry / wątek | 38 | 27 | |
| Zajętość osiągnięta / teoretyczna | 85 % / 100 % | 84 % / 100 % | bez zmian |
| Główne przyczyny przestojów warpów | long_scoreboard 56 %, lg_throttle 39 % | mio_throttle 40 %, short_scoreboard 34 % | |

Jak czytać:

- **V0/V1: kernel czekał na pamięć.** `long_scoreboard` i `lg_throttle` to oczekiwanie na pamięć lokalną/globalną i
  przepełnioną kolejkę jej instrukcji. SM pracowały na 14,6 % możliwości, a L2 na 91,8 %: każdy wątek zapisywał swoje
  `l2p`/`p2l` do pamięci lokalnej, która fizycznie leży w pamięci urządzenia i przechodzi przez L2.
- **V2: kernel czeka na pamięć współdzieloną.** `mio_throttle` (kolejka instrukcji pamięci współdzielonej pełna) i
  `short_scoreboard` (oczekiwanie na wynik z pamięci współdzielonej) to przestoje potoku, który jest blisko SM i
  ma niskie opóźnienie. SM throughput 90 % oznacza, że kernel wykorzystuje sprzęt prawie w pełni, a nie czeka.
- **Dalsze przyspieszanie kernela wymagałoby mniej dostępów do pamięci**, a nie szybszych dostępów. Tablice `l2p`
  i `p2l` są indeksowane dynamicznie (numer kubitu zależy od danych), więc nie mieszczą się w rejestrach. Jedyna
  istotna rezerwa to liczba iteracji pętli routera (np. pomijanie powtórzonych par CX z rozkładu bramki `cp` w QFT),
  ale według prawa Amdahla daje ona niewiele (sekcja „Uzasadnienie końca optymalizacji”).

**Proponowany podpis (`plots-v2/prof_ncu.png`, najlepiej obok `plots/prof_ncu.png`):** „Wykorzystanie zasobów GPU
przez kernel oceny (Nsight Compute, RTX 5080, qft_n12) przed (V0/V1) i po (V2) przeniesieniu danych routera do
pamięci współdzielonej. Ograniczenie przepustowością L2 (91,8 %) zastąpiło wykorzystanie SM na poziomie 90 %;
dostępy do pamięci lokalnej zniknęły.”

## Profil Nsight Systems – podział czasu generacji (sekcja 4.3)

Ten sam pomiar co dla V0 i V1: qft_n12, populacja 262 144, 50 generacji na każdej karcie osobno oraz 20 s na 3
hostach. Raporty: `results/prof-v2`, wykresy: `results/plots-v2/prof_breakdown.png`, `prof_timeline.png`,
`prof_3hosts.png` (odpowiedniki V0 w `results/plots`, V1 w `results/plots-v1`).

**Tabela 7 – średni czas generacji [ms], pojedyncza karta, qft_n12, populacja 262 144**

| Węzeł | Wersja | Generacja | Operatory GA (CPU) | Kernel oceny (GPU) | Kopie H2D + D2H | Udział operatorów | Udział kernela |
|---|---|---:|---:|---:|---:|---:|---:|
| RTX 5080 (AMG-NORTH) | V0 | 48,3 | 44,2 | 3,5 | 0,6 | 92 % | 7 % |
| RTX 5080 (AMG-NORTH) | V1 | 9,2 | 3,2 | 5,3 | 0,7 | 35 % | 58 % |
| RTX 5080 (AMG-NORTH) | V2 | **3,8** | 2,6 | **0,63** | 0,5 | **69 %** | **17 %** |
| RTX 3060 (PS04) | V0 | 94,7 | 83,3 | 10,3 | 1,1 | 88 % | 11 % |
| RTX 3060 (PS04) | V1 | 24,0 | 12,8 | 9,9 | 1,4 | 53 % | 41 % |
| RTX 3060 (PS04) | V2 | 16,2 | 12,7 | 2,1 | 1,3 | 78 % | 13 % |
| RTX 5070 Laptop | V0 | 58,0 | 49,2 | 7,5 | 1,3 | 85 % | 13 % |
| RTX 5070 Laptop | V1 | 29,6* | 6,0 | 22,8* | 0,8 | 20 %* | 77 %* |
| RTX 5070 Laptop | V2 | 8,9* | 6,3 | 1,7* | 0,9 | 71 % | 19 %* |

\* Średnia zawyżona rozgrzewaniem karty laptopa w pierwszej sekundzie (opis w dokumencie V1). Mediana kernela V2 na
laptopie wynosi 1,08 ms (V1 w stanie ustalonym: 5,3 ms).

Mediany czasu kernela (CUPTI, `prof-v2/stats_*_cuda_gpu_kern_sum.csv`): RTX 5080 0,45 ms, RTX 3060 1,88 ms,
RTX 5070 Laptop 1,08 ms. Kernel przyspieszył na każdej karcie: 3060 – 4,6× (9,9 → 2,1 ms, zakres NVTX), laptop – 4,9× (5,3 →
1,1 ms), 5080 – 6,4× względem V0 (2,9 → 0,45 ms).

**Tabela 8 – przebieg 20 s na 3 hostach (qft_n12, populacje z kampanii)**

| Rank | Karta (populacja) | Generacje V0 → V1 → V2 | Generacja [ms] V0 → V1 → V2 | Udział operatorów V2 | Udział kernela V2 |
|---|---|---:|---:|---:|---:|
| 0 | RTX 5080 (262 144) | 454 → 2624 → **5031** | 44,1 → 7,6 → 4,0 | 69 % | 16 % |
| 1 | RTX 3060 (131 072) | 371 → 1721 → **2437** | 54,0 → 11,6 → 8,2 | 64 % | 28 % |
| 2 | RTX 5070 Laptop (65 536) | 1402 → 6043 → **9852** | 14,3 → 3,3 → 2,0 | 68 % | 20 % |

Jak czytać:

- **Wąskie gardło wróciło na CPU.** Na każdym węźle operatory GA zajmują 64–78 % generacji, kernel 13–28 %. Na
  RTX 5080 generacja trwa 3,8 ms, z czego 2,6 ms to operatory, 0,63 ms kernel, 0,54 ms kopie.
- **PS04 (RTX 3060) zyskał najmniej** (24,0 → 16,2 ms), bo jego słabszy procesor już w V1 był wąskim gardłem
  (operatory 12,8 ms nie zmieniły się). Węzły klastra mają teraz to samo wąskie gardło (CPU), ale w różnym stopniu.
- **Generacja w profilu V1 była dłuższa niż w kampanii V1.** Przepustowość kampanii V1 dla qft_n12 (43,1 mln ocen/s)
  odpowiada generacji ok. 6,1 ms, a nie 9,2 ms z profilu. W V2 profil (3,8 ms → 69 mln/s) i kampania (68,6 mln/s)
  się zgadzają. Wolniejszy kernel RTX 5080 w profilu V1 (4,9 ms zamiast 2,9 ms, sekcja „Profil `nsys` V1”) był więc
  cechą tamtej sesji profilowania, a nie wersji V1. Dlatego zysk V1 → V2 bierzemy z kampanii (1,59× dla qft_n12), a
  nie z profilu (2,4×).
- **Obserwacja: kernel RTX 3060 w przebiegu 3-hostowym** ma medianę 2,2 ms przy populacji 131 072, czyli więcej niż
  w przebiegu jednokartowym przy dwukrotnie większej populacji (1,9 ms). Karta jest zajęta tylko przez ok. 28 %
  czasu generacji. Hipoteza: oszczędzanie energii obniża zegar GPU między krótkimi wywołaniami. Profil nie
  zawiera logu `nvidia-smi`, więc tego nie sprawdziliśmy; nie wpływa to na wnioski (kernel to mniejsza część
  generacji).

**Proponowany podpis (`plots-v2/prof_breakdown.png`, obok wykresów V0 i V1):** „Podział czasu generacji na fazy
(Nsight Systems, zakresy NVTX, qft_n12, populacja 262 144), wersja V2. Po przeniesieniu danych routera do pamięci
współdzielonej kernel oceny zajmuje 13–19 % generacji; dominującą częścią na wszystkich węzłach są ponownie
operatory GA na CPU.”

**Proponowany podpis (`plots-v2/prof_timeline.png`):** „Oś czasu kilku generacji wersji V2 na RTX 5080. Wywołanie
kernela trwa ok. 0,45 ms; większą część generacji GPU czeka na operatory GA na CPU.”

**Proponowany podpis (`plots-v2/prof_3hosts.png`):** „Przebieg 20 s na trzech komputerach, wersja V2. W tym samym
czasie wyspy wykonują 1,4–1,9× więcej generacji niż w V1 i 6,6–11× więcej niż w V0.”

## Kampania TTT – tabele i wykresy

Wszystko powstaje z zapisanych wyników (w oknie uv, w katalogu repozytorium):

```powershell
uv run python -m qmap.experiments aggregate --runs results\runs-v2 --out results\v2
uv run python -m qmap.experiments plot --runs results\runs-v2 --out results\plots-v2 --convergence results\runs-v2\rtx5080+rtx5070+rtx3060\qft_n20\rep1
uv run python -m qmap.experiments compare --old results\runs-v1 --new results\runs-v2 --labels v1 v2
uv run python -m qmap.experiments prof-plot --prof results\prof-v2 --out results\plots-v2
```

| Plik | Zawartość |
|---|---|
| `results/v2/aggregate.csv`, `quality.csv` | V2: odsetek sukcesów, mediana i kwartyle TTT, przepustowość, przyspieszenie, efektywność; jakość względem SABRE |
| `results/plots/compare_v1_v2.csv` | V1 i V2 obok siebie, `ttt_ratio` = mediana V1 / mediana V2, `throughput_ratio` = V2 / V1 |
| `results/plots/compare_v1_v2_eps{0.10,0.05,0.02}.png` | wykres słupkowy V1 vs V2, jeden na próg |
| `results/plots-v2/ttt_ecdf_<instancja>_<eps>.png` | ECDF TTT dla V2 |
| `results/plots-v2/convergence_runs-v2_rtx5080+rtx5070+rtx3060_qft_n20_rep1.png` | zbieżność jednego przebiegu na 3 hostach (V2) |
| `results/plots-v2/prof_*.png`, `prof_*.csv` | profil V2 (Nsight Systems i Nsight Compute) |

### Tabela 9 – przepustowość V0 → V1 → V2 (sekcja 4.3)

Mln ocen/s, suma po rankach. W nawiasie stosunek V2/V1; ostatnia kolumna to zysk skumulowany V2/V0 (V0 z tabeli 1
dokumentu V1).

| Konfiguracja | qft_n12 | qft_n20 | qaoa_n16 | qaoa_n24 |
|---|---:|---:|---:|---:|
| rtx5080 | 5,7 → 43,1 → 68,6 (**1,59×**) | 4,9 → 19,6 → 53,2 (**2,71×**) | 5,9 → 63,0 → 73,4 (**1,16×**) | 5,7 → 52,8 → 70,9 (**1,34×**) |
| rtx5080+rtx3060 | 8,4 → 54,7 → 85,7 (**1,57×**) | 7,0 → 24,9 → 68,4 (**2,75×**) | 8,4 → 77,8 → 94,2 (**1,21×**) | 8,1 → 64,3 → 88,0 (**1,37×**) |
| rtx5080+rtx5070 | 10,0 → 60,8 → 94,1 (**1,55×**) | 8,1 → 29,4 → 77,3 (**2,63×**) | 10,0 → 89,2 → 100,8 (**1,13×**) | 9,5 → 75,7 → 100,5 (**1,33×**) |
| rtx5080+rtx5070+rtx3060 | 12,5 → 73,8 → 113,5 (**1,54×**) | 10,3 → 34,0 → 86,1 (**2,53×**) | 12,5 → 103,7 → 122,1 (**1,18×**) | 12,2 → 87,5 → 119,0 (**1,36×**) |

Zysk skumulowany V0 → V2: na samej RTX 5080 **12,0× (qft_n12), 10,9× (qft_n20), 12,4× (qaoa_n16), 12,4×
(qaoa_n24)**; na 3 hostach 9,1×, 8,4×, 9,8×, 9,8×.

Jak czytać:

- **Kolejność zysków jest odwrotna niż w V1.** V1 przyspieszyło operatory (stałe dla danej populacji), więc
  najwięcej zyskały krótkie obwody QAOA. V2 przyspieszyło kernel (rośnie z liczbą bramek CX), więc najwięcej
  zyskuje qft_n20 (380 CX): 2,5–2,75×. qaoa_n16 (najkrótszy) zyskuje tylko 1,13–1,21×, bo u niego kernel był
  już w V1 małą częścią generacji. To ten sam efekt Amdahla co w V1, widziany z drugiej strony.
- **Po V2 przepustowość prawie nie zależy od instancji** (RTX 5080: 53–73 mln/s, w V1: 20–63 mln/s), bo czas
  generacji wyznaczają operatory, które nie zależą od długości obwodu.
- **Proporcje klastra się nie zmieniły.** Udział RTX 5080 w przepustowości 3 hostów to 60 % (qaoa_n16) i 62 %
  (qft_n20), w V1 ok. 61 %. Dołożenie dwóch słabszych węzłów zwiększa przepustowość 1,6–1,7× (V1: 1,65–1,73×).

### Tabela 10 – mediana TTT i odsetek sukcesów V1 → V2 (sekcja 4.3)

Mediana z cenzurowaniem jak w dokumencie V1: przebieg bez sukcesu = +∞, więc przy mniej niż 5/10 sukcesach mediana
jest nieokreślona („> 120 (cenz.)”). Kolumna V1/V2 = ile razy krótsza jest mediana w V2.

**ε = 0,10 (próg najłatwiejszy)**

| Konfiguracja | Instancja | Próg | Sukcesy V1 | Sukcesy V2 | Mediana TTT V1 [s] | Mediana TTT V2 [s] | V1/V2 |
|---|---|---:|---:|---:|---:|---:|---:|
| rtx5080 | qaoa_n16 | 30 | 8/10 | 9/10 | 5,50 | 4,79 | 1,15 |
| rtx5080 | qaoa_n24 | 57 | 10/10 | 10/10 | 6,41 | 4,73 | 1,36 |
| rtx5080 | qft_n12 | 165 | 10/10 | 10/10 | 0,22 | 0,13 | 1,64 |
| rtx5080 | qft_n20 | 720 | 10/10 | 10/10 | 2,57 | 0,97 | 2,66 |
| rtx5080+rtx3060 | qaoa_n16 | 30 | 10/10 | 10/10 | 2,82 | 1,73 | 1,63 |
| rtx5080+rtx3060 | qaoa_n24 | 57 | 10/10 | 10/10 | 4,48 | 3,97 | 1,13 |
| rtx5080+rtx3060 | qft_n12 | 165 | 10/10 | 10/10 | 0,24 | 0,11 | 2,09 |
| rtx5080+rtx3060 | qft_n20 | 720 | 10/10 | 10/10 | 1,13 | 0,64 | 1,78 |
| rtx5080+rtx5070 | qaoa_n16 | 30 | 10/10 | 10/10 | 1,65 | 1,01 | 1,63 |
| rtx5080+rtx5070 | qaoa_n24 | 57 | 10/10 | 8/10 | 2,29 | 2,90 | 0,79 |
| rtx5080+rtx5070 | qft_n12 | 165 | 10/10 | 10/10 | 0,12 | 0,11 | 1,13 |
| rtx5080+rtx5070 | qft_n20 | 720 | 10/10 | 10/10 | 1,04 | 0,40 | 2,61 |
| rtx5080+rtx5070+rtx3060 | qaoa_n16 | 30 | 9/10 | 9/10 | 1,17 | 1,20 | 0,97 |
| rtx5080+rtx5070+rtx3060 | qaoa_n24 | 57 | 9/10 | 10/10 | 2,60 | 1,98 | 1,31 |
| rtx5080+rtx5070+rtx3060 | qft_n12 | 165 | 10/10 | 10/10 | 0,12 | 0,07 | 1,71 |
| rtx5080+rtx5070+rtx3060 | qft_n20 | 720 | 10/10 | 10/10 | 0,68 | 0,25 | 2,69 |

**ε = 0,05**

| Konfiguracja | Instancja | Próg | Sukcesy V1 | Sukcesy V2 | Mediana TTT V1 [s] | Mediana TTT V2 [s] | V1/V2 |
|---|---|---:|---:|---:|---:|---:|---:|
| rtx5080 | qaoa_n16 | 29 | 8/10 | 8/10 | 7,42 | 6,23 | 1,19 |
| rtx5080 | qaoa_n24 | 54 | 8/10 | 8/10 | 10,66 | 7,58 | 1,41 |
| rtx5080 | qft_n12 | 158 | 10/10 | 10/10 | 1,07 | 0,65 | 1,63 |
| rtx5080 | qft_n20 | 687 | 7/10 | 9/10 | 35,00 | 12,88 | 2,72 |
| rtx5080+rtx3060 | qaoa_n16 | 29 | 9/10 | 10/10 | 3,88 | 2,53 | 1,53 |
| rtx5080+rtx3060 | qaoa_n24 | 54 | 9/10 | 9/10 | 8,12 | 7,19 | 1,13 |
| rtx5080+rtx3060 | qft_n12 | 158 | 10/10 | 10/10 | 1,00 | 0,84 | 1,20 |
| rtx5080+rtx3060 | qft_n20 | 687 | 7/10 | 8/10 | 42,41 | 8,80 | 4,82 |
| rtx5080+rtx5070 | qaoa_n16 | 29 | 9/10 | 10/10 | 2,35 | 1,50 | 1,56 |
| rtx5080+rtx5070 | qaoa_n24 | 54 | 9/10 | 6/10 | 4,57 | 74,69 | 0,06 |
| rtx5080+rtx5070 | qft_n12 | 158 | 10/10 | 10/10 | 0,84 | 0,63 | 1,34 |
| rtx5080+rtx5070 | qft_n20 | 687 | 9/10 | 10/10 | 7,69 | 3,01 | 2,56 |
| rtx5080+rtx5070+rtx3060 | qaoa_n16 | 29 | 9/10 | 9/10 | 1,52 | 1,66 | 0,92 |
| rtx5080+rtx5070+rtx3060 | qaoa_n24 | 54 | 8/10 | 8/10 | 3,94 | 3,53 | 1,11 |
| rtx5080+rtx5070+rtx3060 | qft_n12 | 158 | 10/10 | 10/10 | 0,59 | 0,35 | 1,67 |
| rtx5080+rtx5070+rtx3060 | qft_n20 | 687 | 8/10 | 7/10 | 9,52 | 10,01 | 0,95 |

**ε = 0,02 (próg najtrudniejszy)**

| Konfiguracja | Instancja | Próg | Sukcesy V1 | Sukcesy V2 | Mediana TTT V1 [s] | Mediana TTT V2 [s] | V1/V2 |
|---|---|---:|---:|---:|---:|---:|---:|
| rtx5080 | qaoa_n16 | 28 | 5/10 | 5/10 | 36,53 | 35,33 | 1,03 |
| rtx5080 | qaoa_n24 | 53 | 6/10 | 6/10 | 10,66 | 7,58 | 1,41 |
| rtx5080 | qft_n12 | 153 | 9/10 | 9/10 | 4,42 | 2,76 | 1,60 |
| rtx5080 | qft_n20 | 668 | 0/10 | 1/10 | > 120 (cenz.) | > 120 (cenz.) |  |
| rtx5080+rtx3060 | qaoa_n16 | 28 | 5/10 | 8/10 | 8,12 | 5,30 | 1,53 |
| rtx5080+rtx3060 | qaoa_n24 | 53 | 8/10 | 8/10 | 8,48 | 12,04 | 0,70 |
| rtx5080+rtx3060 | qft_n12 | 153 | 8/10 | 9/10 | 7,88 | 2,52 | 3,13 |
| rtx5080+rtx3060 | qft_n20 | 668 | 0/10 | 0/10 | > 120 (cenz.) | > 120 (cenz.) |  |
| rtx5080+rtx5070 | qaoa_n16 | 28 | 8/10 | 9/10 | 2,82 | 3,29 | 0,86 |
| rtx5080+rtx5070 | qaoa_n24 | 53 | 9/10 | 5/10 | 6,18 | 81,37 | 0,08 |
| rtx5080+rtx5070 | qft_n12 | 153 | 10/10 | 9/10 | 3,99 | 5,64 | 0,71 |
| rtx5080+rtx5070 | qft_n20 | 668 | 1/10 | 4/10 | > 120 (cenz.) | > 120 (cenz.) |  |
| rtx5080+rtx5070+rtx3060 | qaoa_n16 | 28 | 7/10 | 8/10 | 3,19 | 1,98 | 1,61 |
| rtx5080+rtx5070+rtx3060 | qaoa_n24 | 53 | 7/10 | 7/10 | 4,32 | 6,52 | 0,66 |
| rtx5080+rtx5070+rtx3060 | qft_n12 | 153 | 9/10 | 10/10 | 3,17 | 1,52 | 2,09 |
| rtx5080+rtx5070+rtx3060 | qft_n20 | 668 | 0/10 | 2/10 | > 120 (cenz.) | > 120 (cenz.) |  |

Podsumowanie (z `compare_v1_v2.csv`):

| | V1 | V2 |
|---|---:|---:|
| Sukcesy, ε = 0,10 (160 przebiegów) | 156 | 156 |
| Sukcesy, ε = 0,05 | 140 | 142 |
| Sukcesy, ε = 0,02 | 92 | 100 |
| Sukcesy qft_n20, ε = 0,02 (40 przebiegów; V0: 3) | 1 | **7** |

Jak czytać:

- **Mediana TTT spadła w 34 z 44 komórek**, w których obie mediany są określone; mediana stosunku V1/V2 wynosi
  1,41×. Według instancji: qft_n20 – 2,64×, qft_n12 – 1,64×, qaoa_n16 – 1,36×, qaoa_n24 – 1,12×. Ta kolejność
  odpowiada zyskom przepustowości z tabeli 9.
- **Zysk TTT jest mniejszy niż w V1** (tam typowo 5–20×), bo przepustowość wzrosła mniej. Przy progu ε = 0,10
  mediana TTT wynosi już 0,07–4,8 s; większość przebiegów kończy się w kilku sekundach.
- **Najtrudniejszy próg qft_n20 (ε = 0,02) osiągnięto 7 razy na 40** (V1: 1 raz, V0: 3 razy). Test Fishera
  p ≈ 0,06: wynik na granicy istotności, ale zgodny z kierunkiem zmian (więcej generacji w tym samym czasie).
- **Jedna komórka wyraźnie gorsza:** rtx5080+rtx5070, qaoa_n24, ε = 0,02 i 0,05 (9/10 → 5/10 i 9/10 → 6/10).
  Test Fishera dla 9/10 vs 5/10: p ≈ 0,14, czyli różnica nieistotna przy n = 10. Ta sama konfiguracja na
  qaoa_n16 i qft_n20 poprawiła się, a dwie pozostałe konfiguracje na qaoa_n24 nie pogorszyły się. Traktujemy to
  jako rozrzut losowy (przy 44 porównaniach jedna wartość p ≈ 0,14 jest spodziewana).

### Tabela 11 – przyspieszenie i efektywność V2 (sekcja 5)

Przyspieszenie = mediana TTT {5080} / mediana TTT konfiguracji; efektywność = przyspieszenie / (przepustowość
konfiguracji / przepustowość {5080}), jak w dokumencie V1. Próg ε = 0,05.

Komórka: przyspieszenie / efektywność.

| Konfiguracja | qft_n12 | qft_n20 | qaoa_n16 | qaoa_n24 |
|---|---:|---:|---:|---:|
| rtx5080+rtx3060 | 0,78 / 0,62 | 1,46 / 1,14 | 2,47 / 1,92 | 1,05 / 0,85 |
| rtx5080+rtx5070 | 1,04 / 0,76 | 4,29 / 2,95 | 4,15 / 3,02 | 0,10 / 0,07 |
| rtx5080+rtx5070+rtx3060 | 1,84 / 1,11 | 1,29 / 0,80 | 3,74 / 2,25 | 2,14 / 1,28 |

Interpretacja jest taka sama jak w V1: wartości efektywności powyżej 1 oznaczają zysk z samej wyspowości (więcej
niezależnych populacji i migracja), a nie z mocy obliczeniowej; pojedyncze wartości skrajne (np. 0,10 dla
rtx5080+rtx5070, qaoa_n24) wynikają z cenzurowanych lub prawie cenzurowanych median przy n = 10.

### `compare_v1_v2_eps*.png` – wykres główny porównania (sekcja 4.3)

**Proponowany podpis:** „Mediana TTT wersji V1 i V2 dla progu ε = 0,05 we wszystkich konfiguracjach i instancjach
(10 przebiegów na słupek). Zysk z szybszego kernela oceny rośnie z długością obwodu: największy dla qft_n20
(380 bramek CX), najmniejszy dla qaoa_n16.”

### Jakość względem SABRE (sekcja 4.3, jedno zdanie)

| Instancja | GA V0 | GA V1 | GA V2 | SABRE min | GA V2 / SABRE |
|---|---:|---:|---:|---:|---:|
| qft_n12 | 150 | 150 | 150 | 51 | 2,94 |
| qft_n20 | 668 | 666 | 664 | 170 | 3,91 |
| qaoa_n16 | 26 | 27 | **25** | 19 | 1,32 |
| qaoa_n24 | 51 | 50 | 51 | 35 | 1,46 |

Najlepszy wynik GA na instancję (minimum ze 40 przebiegów kampanii). Najlepsze wyniki z V2 (25 SWAP dla qaoa_n16,
664 dla qft_n20) są lepsze niż wszystkie wcześniejsze, ale różnice 1–2 SWAP mieszczą się w rozrzucie między
przebiegami. Trzy wersje, różniące się przepustowością ponad 10×, dają w praktyce tę samą jakość. **Lukę względem
SABRE (1,3–3,9×) wyznacza router, a nie szybkość** (ADR 0007).

## Uzasadnienie końca optymalizacji (sekcja 6)

Wymaganie: zakończenie optymalizacji trzeba uzasadnić. Kończymy po V2 z trzech powodów.

**1. Kernel jest blisko granicy sprzętu, a jego udział jest mały.** Po V2 kernel zajmuje 17 % generacji na
RTX 5080 (13–28 % na pozostałych kartach), a Nsight Compute pokazuje 90 % wykorzystania SM. Prawo Amdahla
(RTX 5080, qft_n12, generacja 3,8 ms):

| Kandydat | Usuwana część | Górna granica zysku generacji | Koszt i ryzyko |
|---|---|---:|---|
| Kernel jeszcze szybszy (np. pomijanie powtórzonych par CX z rozkładu `cp`) | ≤ 0,63 ms (kernel → 0) | ≤ 1,20× (realnie ok. 1,1× dla QFT, 0 dla QAOA) | mały, ale zysk znikomy |
| Pamięć *pinned* + strumienie (nakładanie kopii) | ≤ 0,54 ms | ≤ 1,17× | średni |
| Populacja i operatory GA na GPU | operatory 2,6 ms + kopie 0,54 ms | do ok. 3× na RTX 5080 (generacja ≈ kernel + operatory na GPU) | **duży**: przepisanie selekcji, krzyżowania OX, mutacji i RNG na CUDA, nowy strumień liczb losowych, nowe testy równoważności |

Jedynym kandydatem o dużym potencjale jest przeniesienie całego GA na GPU. To nie jest kolejna lokalna
optymalizacja, tylko zmiana architektury: inny podział CPU/GPU, inny strumień liczb losowych (porównanie z V0–V2
tylko rozkładami), nowe ryzyko błędów w operatorach permutacyjnych. Nie da się tego rzetelnie zrobić, sprawdzić
(testy + walidacja 160 przebiegów + profil na 3 hostach) i opisać przed terminem milestone'u 3.

**2. Dalszy wzrost przepustowości nie poprawia wyniku projektu.** Między V0 a V2 przepustowość wzrosła 8–12×, a
najlepsza liczba SWAP zmieniła się o 0–2 i nadal jest 1,3–3,9× gorsza niż SABRE. Przy progach ε = 0,10 i 0,05 TTT
to już sekundy. Przy progu ε = 0,02 przebiegi nie kończą się dlatego, że algorytm utyka w optimum lokalnym
(przedwczesna zbieżność, naiwny router), a nie dlatego, że brakuje mu ocen. Kolejny wzrost przepustowości o
1,1–1,2× (kandydaci o małym koszcie) nie zmieni tego obrazu.

**3. Prawdziwe ograniczenie jest algorytmiczne.** Następny krok, który może zmienić jakość, to router z lookahead
(rozstrzyganie remisów `next_hop` z uwzględnieniem kolejnych bramek). Zmienia on jednak funkcję celu, więc wymaga
nowych progów TTT i nowej kampanii; to iteracja algorytmiczna, zaplanowana na etap badań (milestone 4), a nie
optymalizacja wydajności tego samego algorytmu.

Kolejność wersji i decyzji:

| Wersja | Ograniczenie | Decyzja | Dowód |
|---|---|---|---|
| V0 → V1 | operatory GA na CPU: 85–92 % czasu generacji | zrównoleglenie operatorów (OpenMP, RNG na potomka) | `plots/prof_breakdown.png` (V0); tabela 1 i `compare_v0_v1_eps0.05.png` |
| V1 → V2 | kernel oceny: 58 % generacji RTX 5080; ncu: L2 91,8 %, 89 % ruchu L2 to zapisy pamięci lokalnej | tablice routera i `l2p`/`p2l` w pamięci współdzielonej | `plots-v1/prof_breakdown.png`, `plots/prof_ncu.png`; tabele 6, 9 i `compare_v1_v2_eps0.05.png` |
| V2 → koniec | operatory CPU 64–78 % generacji; kernel 13–28 %, SM 90 %; jakość niezależna od przepustowości | koniec optymalizacji wydajnościowej; dalsza praca algorytmiczna (router z lookahead) w etapie badań | `plots-v2/prof_breakdown.png`, `plots-v2/prof_ncu.png`, tabela jakości |

## Wniosek do sekcji 4 (gotowy akapit do przeredagowania)

> Profil wersji V1 wskazał kernel oceny na GPU jako dominującą część generacji (58 % na RTX 5080), a analiza
> Nsight Compute pokazała, że kernel jest ograniczony przepustowością L2, którą w 89 % zajmowały zapisy tablic
> mapowania kubitów do pamięci lokalnej wątków. W wersji V2 tablice odległości i następnych kroków, lista par CX
> oraz tablice mapowania każdego wątku zostały przeniesione do pamięci współdzielonej; algorytm routingu pozostał
> bez zmian i jest nadal jedną funkcją wspólną dla CPU i GPU. Czas kernela spadł 6,4× względem V0 (0,45 ms na
> RTX 5080), ruch do L2 praktycznie zniknął, a wykorzystanie SM wzrosło z 15 % do 90 %. W kampanii TTT
> (160 przebiegów, wszystkie poprawne w walidacji wektorem stanu) przepustowość wzrosła 1,13–2,75× względem V1,
> najbardziej dla najdłuższego obwodu qft_n20, a mediana TTT spadła w 34 z 44 porównywalnych komórek. Łącznie
> wersje V1 i V2 zwiększyły przepustowość pojedynczej karty RTX 5080 10,9–12,4× względem V0. Po V2 kernel zajmuje
> 13–28 % czasu generacji, a dominują ponownie operatory GA na CPU. Jedynym kandydatem o dużym potencjale byłoby
> przeniesienie całego algorytmu genetycznego na GPU, co jest zmianą architektury, a nie kolejną optymalizacją.
> Jednocześnie jakość rozwiązań (najlepsza liczba SWAP) jest praktycznie taka sama we wszystkich trzech wersjach,
> mimo ponad dziesięciokrotnej różnicy przepustowości. **Wniosek:** dalsze przyspieszanie nie zbliży wyników do
> SABRE; ograniczenie ma charakter algorytmiczny (naiwny router), dlatego kończymy optymalizację wydajnościową na
> wersji V2, a dalsze prace dotyczą algorytmu routingu.

## Zagrożenia trafności (sekcja 4 lub 2.6)

- **n = 10 na komórkę.** Zmiany odsetka sukcesów o 1–4 przebiegi nie są istotne statystycznie (9/10 vs 5/10:
  p ≈ 0,14). Pewne są zmiany przepustowości (miliony ocen) i spójny kierunek zmian mediany TTT w większości komórek.
- **Ten sam strumień liczb losowych co w V1, ale inne przebiegi.** Ziarna 1–10 dają takie same początkowe populacje,
  ale migracja i warunek stopu zależą od czasu, więc przebiegi się rozchodzą. Porównujemy rozkłady.
- **Różne sesje.** V1 w nocy 25/26.11, V2 rano 30.11. Wiersz `rtx5080` (niezależny od sieci i laptopa) daje ten
  sam obraz co reszta tabeli.
- **Brak logu `nvidia-smi`.** Zegarów GPU nie rejestrowano; dwie obserwacje (wolniejszy kernel RTX 5080 w profilu V1,
  wolniejszy kernel RTX 3060 w profilu 3-hostowym V2) pozostają hipotezami o zarządzaniu energią.
- **Profil to jedna instancja** (qft_n12). Udziały faz dla innych instancji wynikają z tabeli 9 (Amdahl).
- **Progi z pilotażu V0.** Te same progi umożliwiają porównanie wersji; najlepsze wyniki V2 (qaoa_n16: 25) są już
  poniżej wartości B z pilotażu.

## Archiwum

Materiał V2 jest częścią wspólnego archiwum: [pakiet-dla-sprawozdania.md](pakiet-dla-sprawozdania.md).
