# Badania wydajności i skalowania (kamień milowy 4)

Dokument opisuje, co mierzymy w Badaniach (M4), jak i jakimi poleceniami to powtórzyć. Wszystkie polecenia uruchamiamy
my; agenci ich nie uruchamiają. Konwencje (okno PowerShell konta `hpc` na AMG-NORTH, `$NM`, `smpd -d` na 3 hostach,
lista kontrolna laptopa): [kampania-iteracja-1.md](kampania-iteracja-1.md), sekcje „Konwencje” i 0. Protokół i
zagrożenia: [protokol-eksperymentow.md](protokol-eksperymentow.md).

## 1. Cele badań

| Nr | Badanie | Pytanie | Narzędzie | Wykresy / tabele |
|----|---------|---------|-----------|------------------|
| B1 | Rozmiar problemu i głębokość lookahead | Jak czas oceny i generacji rośnie z liczbą bramek 2-kubitowych (`cx`) i z `K` (`--lookahead`)? Ile kosztuje `K > 0` względem `K = 0`? | `sweep-node.ps1`, faza `size` | `size_eval_time.png`, `size_gen_time.png`, `lookahead_cost.png` |
| B2 | Populacja: przepustowość i pamięć | Gdzie przepustowość GPU się nasyca? Ile pamięci RAM i VRAM zajmuje populacja? | faza `pop` | `pop_throughput.png`, `pop_memory.png` |
| B3 | Skalowanie wątków OpenMP | Jak przyspiesza część CPU generacji (operatory GA, `ops_time_s`) przy 1…N wątkach? Efektywność? | faza `threads` | `threads_speedup.png`, `threads_speedup.csv` |
| B4 | Pamięć i sieć w przebiegach TTT | Ile pamięci (`peak_rss_bytes`, `gpu_alloc_bytes`) i ile bajtów migrantów na sekundę zużywa przebieg? | kampanie TTT (`summary.json`) | `aggregate` zapisuje `resources.csv` |
| B5 | Skalowanie 1 węzeł -> cały system | Jak TTT i przepustowość zależą od liczby i rodzaju kart (5080; 5080+3060; 5080+5070; 3 karty; dodatkowo 3060 i 5070 osobno)? | kampanie TTT V2 (istniejące) + nowe konfiguracje jednowęzłowe | `aggregate`, `plot`, `compare` |
| B6 | Jakość z lookahead (V3) | Czy `K > 0` poprawia wynik (SWAP) i TTT przy tym samym czasie? | kampania V3 | `aggregate` (`quality.csv`) |

## 2. Metodyka

- **Stała liczba generacji.** Przemiatania (B1–B3) kończą się po `--generations 30` (limit czasu `--max-time 120` na
  krok); `--generations` podajemy zawsze jawnie (domyślnie `qmap_ga` robi 1000). Każdy krok to osobny proces `qmap_ga`
  (jedna wyspa, bez `mpiexec`).
- **Populacja fazy `size`: 65536, 30 generacji.** Podniesione po smoke teście: przy populacji 16384 kernel zachłanny
  liczył się ok. 0,15 ms, więc o czasie oceny decydował narzut uruchomienia, a nie praca kernela (rozmiar problemu
  byłby niewidoczny na wykresie). Przy 65536 osobnikach czas oceny zależy od `G` i `K`.
- **Generacja 0 odrzucona.** Zawiera rozgrzewkę CUDA; średnie `gen_time_s`, `eval_time_s`, `ops_time_s` liczymy z
  generacji >= 1 (jak w `bench-node.ps1`). `evals_per_s` to wartość z ostatniej generacji (średnia skumulowana).
- **Rozgrzewka.** Przed pierwszym pomiarem jeden krótki, nieraportowany przebieg (`qft_n12`, 5 generacji) ustala zegary
  GPU (zwłaszcza laptop).
- **Powtórzenia i ziarna.** `-Reps 3`; ziarno = numer powtórzenia (te same ziarna dla każdego `K`, instancji, hosta).
  Analiza podaje średnią i odchylenie standardowe po powtórzeniach (`sweep_agg.csv`).
- **Reguła TDR.** Jeśli jedna ocena (`max_eval_time_s`) w kroku trwa > 1,0 s, większe `K` (faza `size`, dla danej
  instancji) albo większe populacje (faza `pop`, dla danego `K`) są pomijane (`status = skipped`). Chroni przed resetem
  sterownika Windows (TDR, ok. 2 s).
- **`nvidia-smi`.** Próbkowanie co 500 ms przez cały skrypt (`nvsmi.csv`): zegar SM, temperatura, moc, użycie GPU,
  powody dławienia. Wykres `nvsmi_<host>.png` zaznacza fazy przemiatania.
- **Liczby i daty** zapisywane niezależnie od ustawień regionalnych (kultura niezmienna).
- **Wątki.** `--threads 0` (domyślnie) = wszystkie rdzenie logiczne; w tabeli `threads_speedup.csv` zamieniane na
  `cpu_threads` z `node.json`. Przyspieszenie liczymy względem 1 wątku na czasie operatorów CPU (`ops_time_s`);
  wynik algorytmu nie zależy od liczby wątków.
- **Liczba bramek `cx`** = liczba linii QASM z `cx|cz|cp|rzz|swap` (nasze instancje zawierają tylko `cx`): qaoa 24, 36,
  48, 60, 72, 78 (n = 8…26); qft 56, 132, 240, 380, 552, 702 (n = 8…27).

### Parametry domyślne `sweep-node.ps1`

| Faza | Instancje | `K` | Populacja | Wątki | Kroków (3 powt.) |
|------|-----------|-----|-----------|-------|------------------|
| `size` | wszystkie 12 | 0, 2, 4, 8, 16 | 65536 | domyślnie | 180 |
| `pop` | `qft_n12` | 0, 4 | 4096 … 4194304 (×4) | domyślnie | 36 |
| `threads` | `qft_n12` | 0 | 262144 | 1, 2, 4, 8, 16, 0 | 18 |

Parametry zmieniamy przełącznikami (`-Phases`, `-Reps`, `-Generations`, `-SizePop`, `-Lookaheads`, `-Instances`,
`-PopInstance`, `-Pops`, `-PopLookaheads`, `-ThreadsInstance`, `-ThreadsPop`, `-Threads`, `-MaxTime`; listy to napisy
rozdzielone przecinkami).

### Gdzie co zapisujemy

`results\m4\sweep\<COMPUTERNAME>\` na każdym hoście: `node.json` (sprzęt, sterownik, CUDA, OS, karta sieciowa),
`nvsmi.csv`, `top_cpu_start.txt`, `top_cpu_end.txt` (obciążenie tła), `sweep.csv` (jeden wiersz na krok, dopisywany po
każdym kroku; kolumny `host,phase,instance,cx,lookahead,pop,threads,rep,seed,start,end,generations,best,mean_gen_time_s,
mean_eval_time_s,mean_ops_time_s,max_eval_time_s,evals_per_s,peak_rss_bytes,gpu_alloc_bytes,status`), `logs\` (log i
`summary.json` każdego kroku). Zebrane wyniki analizujemy do `results\plots-m4\`.

Szacunek czasu na jeden węzeł z parametrami domyślnymi: pierwotnie 1–2 h; zmierzone 1,5–3,5 min na węzeł (sekcja 6.10),
bo kroki mają po 30 generacji i większość trwa dziesiątki ms. Dlatego `-timeout 14400` w `mpiexec`.

## 3. Procedura

Okno `hpc` na AMG-NORTH, w `C:\hpc\HPC-quantum-transpilaton`, z `$NM` (patrz kampania-iteracja-1.md).

### 3.1 Aktualizacja i budowa na wszystkich 3 hostach

Przemiatania wymagają **nowego pliku wykonywalnego na każdym hoście** (opcja `--lookahead`, pola `peak_rss_bytes`,
`gpu_alloc_bytes` w `summary.json`). Ten sam commit na trzech komputerach:

```powershell
git pull
cmake -S cpp -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --config Release
# zdalnie (smpd -d działa na hostach), po jednym hoście:
mpiexec -timeout 1800 -genv MPICH_NETMASK $NM -hosts 1 192.168.66.2 1 powershell -NoProfile -Command "Set-Location C:\hpc\HPC-quantum-transpilaton; git pull; cmake -S cpp -B build -G 'Visual Studio 17 2022' -A x64; cmake --build build --config Release"
mpiexec -timeout 1800 -genv MPICH_NETMASK $NM -hosts 1 192.168.66.222 1 powershell -NoProfile -Command "Set-Location C:\hpc\HPC-quantum-transpilaton; git pull; cmake -S cpp -B build -G 'Visual Studio 17 2022' -A x64; cmake --build build --config Release"
# kontrola: trzy identyczne hashe
mpiexec -timeout 60 -genv MPICH_NETMASK $NM @H3 git rev-parse HEAD
```

Jeśli budowa zdalna zawiedzie (brak narzędzi w sesji `smpd`), zbuduj lokalnie na danym komputerze.

### 3.2 Przemiatania na każdym węźle (B1–B3)

Kolejno, po jednym węźle (laptop: zasilacz, tryb wydajności, patrz lista kontrolna):

```powershell
# rank 0 (RTX 5080, lokalnie)
.\scripts\sweep-node.ps1
# RTX 3060 (PS04)
mpiexec -timeout 14400 -genv MPICH_NETMASK $NM -hosts 1 192.168.66.2 1 powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sweep-node.ps1
# RTX 5070 Laptop (HyperX_Zuber)
mpiexec -timeout 14400 -genv MPICH_NETMASK $NM -hosts 1 192.168.66.222 1 powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sweep-node.ps1
```

Skrypt jest wznawialny tylko ręcznie (ponowne uruchomienie nadpisuje `sweep.csv`); po awarii zachowany jest częściowy
`sweep.csv`, a brakujące fazy można powtórzyć przez `-Phases` z innym `-OutDir`.

### 3.3 Zebranie wyników i wykresy

```powershell
.\scripts\collect-results.ps1 -Cluster data\cluster.json -Path results\m4\sweep
uv run python -m qmap.experiments sweep-plot --sweep results\m4\sweep --out results\plots-m4
```

`collect-results.ps1` kopiuje ze zdalnych hostów `sweep.csv`, `node.json`, `nvsmi.csv`, `top_cpu_*.txt`
(logi kroków w `logs\` zostają na hostach). Wynik: `sweep_agg.csv` (średnia i odchylenie po powtórzeniach),
`size_eval_time.png`, `size_gen_time.png`, `lookahead_cost.png`, `pop_throughput.png`, `pop_memory.png`,
`threads_speedup.png`/`.csv`, `nvsmi_<host>.png`.

### 3.4 Skalowanie 1 węzeł -> cały system (B5)

Istniejące kampanie V2 (`results\runs-v2`: `rtx5080`, `rtx5080+rtx3060`, `rtx5080+rtx5070`,
`rtx5080+rtx5070+rtx3060`, 10 powtórzeń, limit 120 s) uzupełniamy o karty osobno, z tymi samymi progami, ziarnami
(ziarno = numer powtórzenia) i limitem. Zakładamy, że dla `K = 0` nowy plik wykonywalny liczy tak samo jak V2
(zachłanny router), więc przebiegi są porównywalne:

```powershell
uv run python -m qmap.experiments plan --cluster data\cluster.json --targets-from results/pilot/targets.csv --configs rtx3060 rtx5070 --reps 10 --max-time 120 --out results/runs-v2 --script run_m4_single.ps1
.\run_m4_single.ps1
.\scripts\collect-results.ps1 -Cluster data\cluster.json -Path results\runs-v2
uv run python -m qmap.experiments aggregate --runs results\runs-v2 --out results\v2
uv run python -m qmap.experiments plot --runs results\runs-v2 --out results\plots-v2
```

**Konfiguracje jednowęzłowe innych hostów.** Pierwszy host konfiguracji to rank 0. `plan` generuje dla konfiguracji
`rtx3060` polecenie `mpiexec -n 1 -host 192.168.66.2 ...`, które uruchamia `qmap_ga` zdalnie (tak samo jak rangi 1 i 2
w przebiegach wielohostowych), więc skrypt wystarczy uruchomić na AMG-NORTH. Konsekwencje:

- rank 0 jest zdalny, więc `summary.json`, `best.qasm`, `best.json` i `run_r0.csv` powstają **na zdalnym hoście**
  (pod `C:\hpc\HPC-quantum-transpilaton\results\runs-v2\rtx3060\...`); lokalnie powstaje tylko `stdout.txt`;
- sprawdzenie wznowienia w skrypcie (`Test-Path ...summary.json`) widzi pliki lokalne, więc **przed ponownym
  uruchomieniem skryptu** zbierz wyniki (`collect-results.ps1` kopiuje teraz także `summary.json` i `best.*`),
  inaczej przebiegi zostaną powtórzone;
- do `aggregate` i `validate-runs` potrzebne są zebrane pliki; po zebraniu układ katalogów jest taki sam jak dla
  konfiguracji z rank 0 lokalnym.

Alternatywa bez zdalnego rank 0: uruchomić `plan --configs rtx3060` i skrypt bezpośrednio na tym hoście (wymaga
Pythona i `uv` na nim).

### 3.4a Nocny łańcuch `scripts\night-m4.ps1`

Jedna noc obejmuje przemiatania (B1–B3) na trzech hostach, kampanie jednowęzłowe (B5) i kampanie jakości V3 (B6).
Skrypty kampanii generuje `plan` w oknie z `uv`; sam łańcuch uruchamiamy z okna `hpc` (bez `uv`).

```powershell
# okno z uv, w katalogu repozytorium
uv run python -m qmap.experiments plan --cluster data\cluster.json --targets-from results/pilot/targets.csv --configs rtx3060 rtx5070 --reps 10 --max-time 120 --out results/runs-v2 --script run_m4_single.ps1
foreach ($k in 0, 2, 4) {
  uv run python -m qmap.experiments plan --cluster data\cluster.json --configs rtx5080+rtx5070+rtx3060 --instances qft_n12 qft_n20 qaoa_n16 qaoa_n24 --target -1 --reps 10 --max-time 120 --lookahead $k --out results/runs-v3-k$k --script run_v3_k$k.ps1
}

# okno hpc na AMG-NORTH (rank 0)
.\scripts\night-m4.ps1
```

Kolejność: (1) `sweep-node.ps1` na wszystkich trzech hostach naraz (lokalnie plus dwa zdalne zadania `mpiexec`) i
zebranie `results\m4\sweep`; (2) po kolei `run_m4_single.ps1`, `run_v3_k0.ps1`, `run_v3_k2.ps1`, `run_v3_k4.ps1`, każda
z zebraniem zdalnych plików (`collect-results.ps1`). Błąd zebrania jednego hosta nie przerywa nocy. Wyjścia:

| Co | Gdzie |
|----|-------|
| przemiatania (3 hosty) | `results\m4\sweep\<host>\`, konsola `results\m4\sweep_<ip>.txt` |
| kampanie jednowęzłowe (`rtx3060`, `rtx5070`) | `results\runs-v2` |
| kampanie jakości V3 | `results\runs-v3-k0`, `results\runs-v3-k2`, `results\runs-v3-k4` |
| dziennik postępu | `results\m4\night.log` |

Przełączniki: `-SkipSweep` (tylko kampanie), `-Campaigns` (inna lista skryptów), `-RemoteHosts`, `-NM`, `-Cluster`.

### 3.5 Kampania jakości V3 (B6)

Protokół: `K` w {0, 2, 4}, konfiguracja 3 węzłów (`rtx5080+rtx5070+rtx3060`), 4 instancje (`qft_n12`, `qft_n20`,
`qaoa_n16`, `qaoa_n24`) × 10 ziaren, limit 120 s, `--target -1` (przebieg do końca limitu: mierzymy jakość najlepszego
wyniku w stałym czasie, nie czas do celu). Polecenia `plan` i uruchomienie jak w 3.4a; po zebraniu:

```powershell
foreach ($k in 0, 2, 4) {
  uv run python -m qmap.experiments aggregate --runs results\runs-v3-k$k --out results\v3-k$k
}
```

#### Dlaczego `K = 0` w tym samym protokole 120 s

Kampania V2 kończyła przebiegi po osiągnięciu progów (TTT), więc nie ma w niej „najlepszego wyniku po 120 s”, który
dałoby się uczciwie zestawić z `K > 0`. Dlatego `K = 0` uruchamiamy w identycznym protokole (te same instancje, ziarna,
konfiguracja i limit): jedyną różnicą między `K = 0, 2, 4` jest router. Dla `K = 0` kod liczy co do bitu tak samo jak V2.

#### Dlaczego jednocześnie `K = 2` i `K = 4`

Smoke test (zob. [dziennik-decyzji.md](dziennik-decyzji.md), 2026-12-13) nie rozstrzygnął między nimi: na qft_n27
`K = 2` dał 359, a `K = 4` 358 SWAP-ów; głębsze okna (`K = 8`: 452, `K = 16`: 503) były gorsze, więc ich w kampanii
nie ma. Wybór między 2 i 4 zależy od jakości i kosztu oceny w 120 s, czego smoke test (5 generacji) nie pokazuje.

### 3.6 Pamięć i sieć (B4)

Nowe `summary.json` zawierają `peak_rss_bytes`, `gpu_alloc_bytes`, `migration_bytes_sent`,
`migration_bytes_received`, `time_s`, `lookahead`. `aggregate` zapisuje (obok `aggregate.csv`) `resources.csv`: średnia
pamięć i bajty migrantów na sekundę na (konfigurację, instancję), tylko jeśli przebiegi zawierają te pola (starsze
przebiegi V0–V2 ich nie mają).

### 3.7 Testy

```powershell
uv run pytest python/tests/test_experiments.py
```

## 4. Złożoność (RAM/PRAM)

Analiza dotyczy wariantu końcowego (V3: OpenMP + kernel ze współdzieloną pamięcią + router z lookahead; `K = 0` to
V2). Oznaczenia: `G` – liczba bramek 2-kubitowych (`cx`), `n = n_phys` (27), `D` – średnica grafu (12 dla Falcon27;
każda bramka kosztuje najwyżej `D-1` SWAP-ów), `Δ` – maksymalny stopień (3 dla heavy-hex), `k` – głębokość lookahead
(`--lookahead`), `P` – populacja wyspy, `e` – liczba elit, `t` – rozmiar turnieju, `R` – liczba rang (wysp), `T` – liczba
wątków OpenMP, `g` – liczba generacji. Dostęp do tablic `dist` i `next_hop` to `O(1)`; `dist` i `next_hop` liczy
się raz (BFS, `O(n·(n+m))`), pomijalnie. Oznaczenie „pesymistyczny” = górne ograniczenie z kodu; „typowy” = obserwowany.

### 4.1 Router dla jednego osobnika

| Router | Czas (pesymistyczny) | Pamięć | Uwagi |
|--------|----------------------|--------|-------|
| zachłanny `route` (`K = 0`) | `O(G·D)` | tablice wspólne `O(n² + G)`, na osobnika `O(n)` (`l2p`, `p2l`) | pętla `while dist > 1`: najwyżej `D-1` SWAP-ów na bramkę, każdy `O(1)` dzięki `next_hop` |
| lookahead `route_lookahead` (`K = k > 0`) | `O(G·D·Δ·(1+k))` | j.w. plus tablica sąsiadów `O(n·Δ)`, `O(1)` dodatkowo na osobnika | na SWAP: przegląd co najwyżej `2Δ` sąsiadów z listy posortowanej rosnąco (V3.1; w V3.0 przegląd wszystkich `n` fizycznych kubitów, `O(G·D·(n + Δ·k))`) i ocena każdego po `k` bramkach |

Typowo liczba SWAP-ów na bramkę jest dużo mniejsza od `D-1` (qft_n27, zachłanny: 1751 SWAP-ów na 702 bramki, czyli
ok. 2,5 na bramkę), więc rzeczywisty czas to ok. `G·2,5` kroków, nie `G·11`. Dodatkowo każdy osobnik kosztuje `O(n)` na
wczytanie permutacji do `l2p`/`p2l`.

### 4.2 Ocena populacji (RAM i PRAM)

| Model | Zachłanny | Lookahead | Praca |
|-------|-----------|-----------|-------|
| RAM (1 procesor) | `O(P·G·D)` | `O(P·G·D·Δ·(1+k))` | = czas |
| PRAM (CREW, `P` procesorów, jeden na osobnika) | `O(G·D)` | `O(G·D·Δ·(1+k))` | `O(P·G·D)` – praca optymalna |

Osobniki są niezależne: brak komunikacji i zapisów do wspólnych komórek; tablice `dist`, `next_hop`, `pairs` są
tylko czytane współbieżnie (stąd CREW). Do tego dochodzi `O(P·n)` na przesłanie populacji do GPU (host -> device).

Rzeczywisty GPU nie jest PRAM-em z `P` procesorami: współbieżnie rezydentnych wątków jest `W` (liczba SM × wątki na SM
ograniczone m.in. pamięcią współdzieloną, zob. 4.6), a `P >> W`. Czas oceny to więc w przybliżeniu
`⌈P / W⌉ · O(G·D·…)` – liniowy w `P`, gdy `P > W`, i niemal stały (zdominowany narzutem uruchomienia), gdy `P < W`.
Ponadto wątki warpu wykonują różną liczbę SWAP-ów (różne `l2p`), więc występuje rozbieżność warpu: czas warpu to
maksimum po jego 32 osobnikach, a nie średnia; rzeczywisty czas jest bliższy pesymistycznemu `G·D` niż typowemu `G·2,5`.

### 4.3 Jedna generacja na CPU (operatory GA)

Kod: `run_ga` (`ga.cpp`), operatory w `ga.hpp`. Osobnik ma `n` genów (permutacja fizycznych kubitów).

| Operacja | RAM | Z `T` wątkami (PRAM-owo) | Uwagi |
|----------|-----|--------------------------|-------|
| selekcja turniejowa (2 rodziców) | `O(P·t)` | `O(P·t / T)` | `t` losowań na rodzica |
| krzyżowanie OX (z prawdop. `p_c`) | `O(P·n)` | `O(P·n / T)` | OX na permutacji: kopia segmentu + jedno przejście po drugim rodzicu = `O(n)`; tablica `used[256]` zerowana `O(1)` względem `n` |
| mutacja (zamiana dwóch genów) | `O(P)` | `O(P / T)` | `O(1)` na osobnika; kopia dziecka `O(n)` wlicza się do krzyżowania |
| elityzm: `iota` + `std::partial_sort` na indeksach | `O(P + P·log e)` | sekwencyjnie | nie jest zrównoleglony; kopia `e` elit `O(e·n)` |
| imigrant (`IslandView::immigrate`) | `O(P + n)` na imigranta | sekwencyjnie | liniowe szukanie najgorszego osobnika |
| statystyki generacji (suma, najlepszy) | `O(P)` | sekwencyjnie | |

Razem na generację (RAM): `O(P·t + P·n + P·log e)`; przy typowych `t`, `log e` = O(1)–O(log P) dominuje `O(P·n)`.
Z `T` wątkami operatory dają `O(P·(t + n)/T)`, ale część sekwencyjna (elityzm, statystyki, imigranci) `O(P·log e)`
ogranicza przyspieszenie (prawo Amdahla) – to jest przedmiotem B3. Każde dziecko ma własny generator (SplitMix64 z
ziarna `(generacja, i)`), więc wynik nie zależy od `T` i wątki nie współdzielą stanu.

### 4.4 Migracja

Wiadomość migranta ma `n + 4` bajtów (geny + `int` fitness; 31 B dla `n = 27`). Co zdarzenie migracji wyspa wysyła
do `R-1` innych rang (topologia `all`; w `ring` – do jednej).

| Wielkość | `all` | `ring` |
|----------|-------|--------|
| wiadomości na wyspę na zdarzenie | `R-1` | 1 |
| bajty na wyspę na zdarzenie | `O(R·n)` | `O(n)` |
| bajty sumarycznie na zdarzenie (cały system) | `O(R²·n)` | `O(R·n)` |
| pamięć na wiadomość | `O(n)` (bufor na stercie do zakończenia `MPI_Isend`) | `O(n)` |
| przetwarzanie odebranych migrantów na wyspie | `O((R-1)·P)` (po jednym `immigrate`) | `O(P)` |

Interwał jest adaptacyjny (`adaptiveB`: po poprawie połowa interwału, bez poprawy podwojenie, maks. `g`), więc liczba
zdarzeń migracji w przebiegu to od `O(log g)` (brak poprawy) do `O(g)` (ciągłe poprawy). Koszt sieci jest przy tym
pomijalny: `31 B × 2 odbiorców` na zdarzenie przy `R = 3`. Migracja jest asynchroniczna (`MPI_Isend`, `MPI_Iprobe`):
brak bariery między generacjami.

### 4.5 Cały przebieg i pamięć

Czas całego przebiegu (RAM, jedna wyspa): `O(g·(P·G·D + P·n + P·log e))`, z lookahead `O(g·(P·G·D·Δ·(1+k) + P·n))`.
Człon oceny dominuje, gdy `G·D` jest duże względem `n` (qft_n27: `G·D` rzędu `10³–10⁴` względem `n = 27`). W modelu
wyspowym z `R` wyspami o populacjach `P_r` czas na generację wyznacza najwolniejsza wyspa (maks. po `r` z
`O(P_r·G·D / W_r + P_r·n / T_r)`); wyspy nie czekają na siebie, więc szybsza wyspa robi więcej generacji (stąd
heterogeniczne karty 5080/5070/3060 nie spowalniają się nawzajem, ale narzucają rozwiązanie wolniejszym).

Pamięć:

| Gdzie | Ile | Dla qft_n27 (`G = 702`, `n = 27`) |
|-------|-----|-----------------------------------|
| host (wyspa) | `2·P·n` (populacja rodziców i dzieci) `+ 8·P` (`fit`, `order`) `+ O(R·n)` bufory migrantów | `P = 65536`: 3,5 MB + 0,5 MB |
| GPU, pamięć globalna | `P·n + 4·P + 2·n² + n·Δ + 2·G` bajtów (`d_pop_`, `d_out_`, `dist`+`next_hop`, tablica sąsiadów, `pairs`) | `P = 262144`: 8,1 MB |
| GPU, pamięć współdzielona na blok | `state_offset + 2·n·kRow`, `state_offset = (2·n² + n·Δ + 2·G + 3) & ~3`, `kRow = 256 + 4` | V3.1: `2944 + 14040 = 16984 B` (ok. 16,6 KiB); V3.0 bez tablicy sąsiadów: 16 904 B |

Pamięć współdzielona rośnie jak `O(n² + n·Δ + G + B·n)` (`B = 256` – rozmiar bloku) i ma twardy limit 48 KiB: dla `n = 27`
dopuszcza `G` do ok. 16 780 bramek (`(49152 − 1458 − 81 − 14040)/2`); większe obwody wymagałyby innego rozwiązania. Ta pamięć
na blok ogranicza też liczbę rezydentnych bloków na SM, czyli `W` z 4.2.

**Kontrola wzoru `gpu_alloc_bytes` względem pomiaru** (`P·n + 2G + 2n² + 4P`, od V3.1 dodatkowo `+ n·Δ = 81` B na
tablicę sąsiadów; `n = 27`, bo każda instancja leży na Falcon27). Poniższe zmierzone wartości pochodzą z V3.0, więc w V3.1
oczekujemy każdej o 81 B większej (`8 128 267` i `510 847`); potwierdzone pomiarem V3.1 (np. `P = 262144`: 8 128 267 B):

- qft_n12 (`G = 132`), `P = 262144`: `262144·27 = 7 077 888`; `4·262144 = 1 048 576`; `2G = 264`; `2·729 = 1458`; razem
  `8 128 186` B – zgodne ze zmierzonym `gpu_alloc_bytes = 8128186` (smoke test).
- qft_n27 (`G = 702`), `P = 16384`: `442 368 + 65 536 + 1404 + 1458 = 510 766` B – zgodne ze zmierzonym `510766`.

### 4.6 Jak zweryfikujemy empirycznie

- **Faza `size`** (stałe `K`, stała `P`): czas oceny na osobnika powinien rosnąć liniowo z `G` – nachylenie prostej
  w skali log-log ok. 1 (typowo nieco mniej, bo SWAP-ów na bramkę nie jest stała); stosunek kosztu `K > 0` do `K = 0`
  (`lookahead_cost.png`) rośnie z `K`, zgodnie z członem `(1 + k)` (w V3.0 `(n + Δk)`).
- **Faza `pop`**: pamięć urządzenia (`gpu_alloc_bytes`) liniowa w `P` z wyrazem wolnym ok. 3 KB; przepustowość
  (`evals_per_s`) rośnie z `P`, a po przekroczeniu liczby rezydentnych wątków `W` nasyca się (czas oceny staje się
  liniowy w `P`).
- **Faza `threads`**: przyspieszenie `ops_time_s` poniżej liniowego przez sekwencyjny elityzm i statystyki (4.3).
- **Pamięć współdzielona**: wzór `shared_bytes` sprawdzamy bezpośrednio na instancjach (np. 16 984 B dla qft_n27 w V3.1).

## 5. Iteracja V3.0 → V3.1: lista sąsiadów w routerze lookahead

### 5.1 Cel

Skrócić czas kernela z lookahead (`K > 0`) bez zmiany wyniku: V3.1 ma dawać wynik identyczny co do bitu z V3.0
(te same SWAP-y, zdarzenia i końcowe tablice `l2p`/`p2l`), a `K = 0` nadal ma być równoważny routerowi zachłannemu.
Kod V3.0 jest zapisany w `results/m4/v3.0/COMMIT.txt`.

### 5.2 Profil (Nsight Compute, RTX 5080, qft_n12, populacja 65536)

Raporty V3.0: `results/m4/v3.0/prof/ncu_k0`, `ncu_k4` (zestawienie `results/prof-v3/ncu_summary.csv`); raporty V3.1:
`results/prof-v3/ncu_k0`, `ncu_k4` (zestawienie `results/prof-v3/ncu_summary_v31.csv`). Profil `K = 0` po zmianie: 0,205 ms,
39,4 M instrukcji, 18,7 aktywnych wątków (bez zmian, zgodnie z oczekiwaniem: ścieżka zachłanna nie korzysta z listy sąsiadów).

| Metryka | zachłanny `K = 0` | lookahead `K = 4` (V3.0) | lookahead `K = 4` (V3.1) |
|---------|-------------------|--------------------------|--------------------------|
| czas kernela | 0,20 ms | 4,01 ms (20×) | **1,09 ms (5,3×; 3,7× szybciej niż V3.0)** |
| instrukcje | 39,6 M | 1742,9 M (44×) | **412,7 M (10×; 4,2× mniej niż V3.0)** |
| aktywne wątki w warpie (z 32) | 18,8 | 4,6 | 6,3 |
| IPC | 1,36 | 2,76 | 2,56 |
| rejestry na wątek | 33 | 33 | 32 |
| odczyty ze współdzielonej | 8,3 M | 186,5 M (22×) | 68,1 M (8×; 2,7× mniej niż V3.0) |
| pamięć lokalna, DRAM | 0, 1,9 % | 0, 1,2 % | 0, 0,8 % |
| główne przyczyny stalli | short_scoreboard 49 %, mio_throttle 17 %, wait 16 % | short_scoreboard 36 %, wait 30 %, selected 13 % | short_scoreboard 47 %, wait 24 %, selected 12 % |

### 5.3 Diagnoza

`route_lookahead()` przy każdym SWAP-ie przegląda wszystkie `n_phys` fizycznych kubitów `w` dla obu stron
(test `dist[p][w] == 1`), zanim oceni co najwyżej `2Δ` kandydatów. Każdy SWAP kosztuje więc `O(n_phys)` rozgałęzionych
odczytów z pamięci współdzielonej, a wątki w warpie rozchodzą się na `continue` (4,6 z 32 aktywnych wątków). Stąd 44× więcej
instrukcji i 22× więcej odczytów ze współdzielonej niż w wariancie zachłannym. Pamięć lokalna i DRAM nie są
problemem (0 i ok. 1 %).

### 5.4 Zmiana

- `Device` dostaje `max_degree` oraz `neighbors` (`n·max_degree` bajtów; wiersz `p` to sąsiedzi `p` rosnąco, dopełnieni
  `kEmpty`), budowane w jednej funkcji `make_device()`, więc obejmuje też `load_device()` i grafy testowe.
- `route_lookahead(pairs, n_pairs, l2p, p2l, dist, nbr, max_deg, n_phys, k, on_swap)` iteruje po co najwyżej `Δ`
  sąsiadach strony zamiast po wszystkich `n_phys`; kolejność kandydatów (A: ruchy `a` rosnąco po `w`, potem B: ruchy `b`)
  jest ta sama, więc wynik jest identyczny. `route_k` i `count_swaps(..., k)` dostają `nbr` i `max_deg`.
- Kernel GPU kopiuje tablicę sąsiadów do pamięci współdzielonej obok `dist` i `next_hop` (`n·Δ` bajtów, 81 B dla Falcon27);
  `shared_bytes()` i `state_offset()` uwzględniają ją, a tablica jest liczona w `gpu_alloc_bytes`.
- Złożoność na SWAP spada z `O(n + Δ·k)` do `O(Δ·(1+k))`, cały router: `O(G·D·Δ·(1+k))` (sekcja 4).

### 5.5 Oczekiwany efekt (tylko szacunek)

Mniej instrukcji i odczytów ze współdzielonej (pętla po `n = 27` zastąpiona pętlą po `Δ = 3`) oraz mniejsza rozbieżność
wątków. Liczby przed pomiarem nie były podawane; wynik pomiaru w 5.9.

### 5.6 Weryfikacja

- `test_lookahead_matches_full_scan` (`cpp/tests/test_main.cpp`): lokalna implementacja referencyjna
  `route_lookahead_scan` (pełny przegląd z V3.0) porównana z nowym routerem dla `K` w {1, 2, 4, 8}, wszystkich instancji
  i kilku losowych układów: te same SWAP-y, zdarzenia i końcowe tablice.
- `test_neighbor_lists`: sąsiedzi Falcon27 mają `dist == 1`, są ułożeni rosnąco, ich liczba równa stopniowi, `max_degree == 3`,
  reszta wiersza to `kEmpty`.
- Dotychczasowe testy równoważności (`K = 0` ≡ zachłanny) i poprawności przechodzą nową ścieżką; test GPU vs CPU dla
  `K = 4` (`test_gpu`) potwierdza zgodność kernela z hostem.

### 5.7 Pomiar

Dane V3.0 są zachowane w `results/m4/v3.0/{sweep,plots,prof}` (przemiatanie rozmiaru, populacji i wątków na RTX 5080 oraz
ncu). V3.1 mierzymy tymi samymi poleceniami:

```powershell
# przemiatanie na AMG-NORTH (nadpisuje results\m4\sweep\AMG-NORTH; V3.0 jest w results\m4\v3.0)
.\scripts\sweep-node.ps1 -Phases size,pop
# profil ncu: z konsoli PowerShell uruchomionej jako administrator (ERR_NVGPUCTRPERM)
foreach ($k in 0,4) { ncu --set full -k regex:fitness -c 3 -o results\prof-v3\ncu_k$k build\Release\qmap_ga.exe --instance data\instances\qft_n12.qasm --device data\devices\falcon27.json --pop 65536 --generations 3 --seed 1 --lookahead $k }
```

### 5.8 Obserwacje z przemiatania V3.0 (RTX 5080, populacja 65536, 30 generacji, 3 powtórzenia, wszystkie 234 kroki `ok`)

- **Czas oceny na osobnika** (qft_n27): `K = 0` 0,019 µs, `K = 2` 0,24 µs, `K = 4` 0,33 µs, `K = 8` 0,55 µs,
  `K = 16` 1,00 µs.
- **Nachylenie log-log czasu względem liczby CX**: ok. 1,0–1,1 dla `K > 0` (zgodnie z `O(G·...)`); dla `K = 0` tylko 0,24
  (QAOA) i 0,56 (QFT), bo kernel zachłanny trwa 0,3–1,3 ms i dominuje stały narzut uruchomienia i kopii.
- **Mediana najlepszego wyniku po 30 generacjach**: qft_n27: `K = 0` 1685, `K = 2` 353, `K = 4` 352, `K = 8` 438,
  `K = 16` 476; qaoa_n26: 89, 71, 68, 66, 64 (dla `K` = 0, 2, 4, 8, 16).
- **Wątki** (qft_n12, populacja 262144): przyspieszenie 2,06 / 4,14 / 8,02 / 11,7 / 19,3 dla 2 / 4 / 8 / 16 / 32 wątków;
  efektywność ok. 1,0 do 8 wątków, 0,73 przy 16 (prawdopodobnie przejście między dwoma 8-rdzeniowymi CCD układu
  9950X3D) i 0,60 przy 32 (SMT).
- **Populacja**: przepustowość zachłannego routera osiąga szczyt 61 M ocen/s przy `P = 262144`, potem spada, bo operatory
  CPU rosną liniowo z `P`; `K = 4` nasyca się przy ok. 20 M/s dla `P = 4M`.
- **Pamięć**: `gpu_alloc_bytes` zgadza się ze wzorem co do bajta; RSS hosta to ok. 122 MB + 62 B na osobnika (model
  `2n + 8 = 62 B`).

### 5.9 Wynik V3.1 (RTX 5080, te same polecenia i parametry co 5.8; wszystkie 234 kroki `ok`)

- **Jakość bez zmian, bit w bit**: we wszystkich 234 krokach (te same instancje, `K`, populacje, ziarna) najlepszy wynik
  V3.1 jest identyczny jak w V3.0 – potwierdza to w praktyce równoważność z testu `test_lookahead_matches_full_scan`.
- **Kernel** (ncu, qft_n12, `K = 4`): 4,01 → 1,09 ms (3,7×), instrukcje 4,2× mniej, odczyty ze współdzielonej 2,7× mniej,
  aktywne wątki w warpie 4,6 → 6,3 z 32. Rozbieżność pozostaje główną stratą (różna liczba SWAP-ów na osobnika), ale
  koszt jednego SWAP-a spadł z `O(n + Δk)` do `O(Δ(1 + k))`.
- **Przyspieszenie oceny V3.0 → V3.1** (średni czas oceny populacji, przemiatanie `size`, `P = 65536`):

| `K` | 0 | 2 | 4 | 8 | 16 |
|-----|---|---|---|---|----|
| zakres po 12 instancjach | 1,05–1,22× | 2,6–4,7× | 2,7–4,1× | 2,6–3,7× | 2,6–3,6× |

  Dla `K = 0` kod się nie zmienił; 5–20 % różnicy to zmienność między sesjami pomiarowymi (inne zegary/obciążenie GPU),
  co należy traktować jako niepewność pomiaru czasu krótkich kerneli. Podobnie przemiatanie wątków (kod bez zmian) dało
  efektywność 0,99 / 0,97 / 0,94 / 0,69 / 0,54 zamiast 1,03 / 1,04 / 1,00 / 0,73 / 0,60 – rozrzut rzędu 5–10 % między sesjami.
- **Przepustowość** (`qft_n12`, przemiatanie `pop`): `K = 4` maksimum 18,4 → 44,4 M ocen/s (`P = 1M`), czyli 2,4×; dla
  `K = 4` przy `P = 262144` 17,1 → 41,7 M/s. `K = 0`: 61 → 70 M/s (zmienność jak wyżej).
- **Pamięć GPU**: +81 B (tablica sąsiadów 27 × 3), dokładnie zgodnie ze wzorem.

## 6. Wyniki

Materiał źródłowy do sprawozdania (nie finalna proza). Wszystkie liczby pochodzą z zapisanych wyników w `results/`
(katalog w `.gitignore`); polecenia i parametry – sekcja 3. Dane zebrała noc 2026-12-13/14 (`results/m4/night.log`,
łańcuch `scripts/night-m4.ps1`, kod = `main`, commit `d1f8a10`, wersja V3.1). Wszystkie przebiegi walidowane
(`validate.json`, CheckMap + test strukturalny + wektor stanu), wszystkie `valid`.

| Dane | Gdzie | Zakres |
|------|-------|--------|
| przemiatania B1–B3 (3 hosty) | `results/m4/sweep/{AMG-NORTH,PS04,HYPERX_ZUBER}/` (`sweep.csv`, `node.json`, `nvsmi.csv`); agregat `results/plots-m4/sweep_agg.csv` | 3 × 234 kroków, wszystkie `ok` (0 pominiętych przez regułę TDR) |
| wykresy B1–B3 | `results/plots-m4/` (`size_eval_time.png`, `size_gen_time.png`, `lookahead_cost.png`, `pop_throughput.png`, `pop_memory.png`, `threads_speedup.png`/`.csv`, `nvsmi_<host>.png`) | |
| poprzednie przemiatanie RTX 5080 (V3.1, popołudnie 2026-12-13) | `results/m4/v3.1/sweep-AMG-NORTH` | 234 kroki; V3.0: `results/m4/v3.0` |
| TTT: 1 węzeł -> system (B5) | `results/runs-v2/<konfiguracja>/`; agregaty `results/m4/agg-v2/{aggregate,quality,resources}.csv`; ECDF `results/m4/plots-v2/ttt_ecdf_<instancja>_eps<ε>.png` | 6 konfiguracji × 4 instancje × 10 powt. = 240 przebiegów, 120 s |
| jakość V3 (B6) | `results/runs-v3-k{0,2,4}/`; agregaty `results/m4/agg-v3-k{0,2,4}/` | 3 × 40 przebiegów, 3 węzły, 120 s, `--target -1` |

### 6.1 Środowisko (z `node.json`)

| Host | CPU (rdzenie / wątki) | RAM | GPU (VRAM) | PCIe | Sterownik | Populacja w TTT (`data/cluster.json`) |
|------|-----------------------|-----|------------|------|-----------|--------------------------------------|
| AMG-NORTH (rank 0) | Ryzen 9 9950X3D (16 / 32) | 31,1 GB | RTX 5080 (16 GB; limit mocy 360 W) | gen5 x16 | 621.24 | 262 144 |
| PS04 | i5-10400 (6 / 12) | 31,9 GB | RTX 3060 (12 GB; 170 W) | max gen3 x16 | 617.14 | 131 072 |
| HYPERX_ZUBER (laptop) | i7-14650HX (16 / 24; rdzenie P+E) | 15,6 GB | RTX 5070 Laptop (8 GB) | gen5, łącze x8 (max x16) | 621.47 | 65 536 |

Wspólne: Windows 11 Pro build 26300, CUDA 12.9 (nvcc 12.9.86), sieć 1 Gbps (AMG-NORTH przez wirtualną kartę Hyper-V).
Zasilanie/zegary w trakcie przemiatania (`nvsmi.csv`, próbki z użyciem GPU >= 50 %): RTX 5080 zegar SM 2647–2662 MHz,
średnio 100 W (maks. 121 W), 55 °C; RTX 3060 do 1972 MHz, 83 W, 55 °C; RTX 5070 Laptop 1087–2767 MHz, 57 W, maks.
72,5 °C, powód ograniczenia `0x4` (SW power cap) w 34 z 67 próbek aktywnych – zegar laptopa nie jest stały
(zagrożenie trafności, zob. 6.10). Kod `0x400` występuje na wszystkich wierszach (także w bezczynności), więc nie
niesie informacji o dławieniu i nie jest interpretowany.

### 6.2 B1: rozmiar problemu i głębokość lookahead (faza `size`, `P = 65536`, 30 generacji, 3 powt.)

Średni czas oceny populacji na generację (kopie + kernel), `qft_n27` (702 `cx`), V3.1:

| `K` | RTX 5080 [ms] | RTX 5070 Laptop [ms] | RTX 3060 [ms] | 5080 [µs/osobnik] | koszt względem `K = 0` (5080 / 5070L / 3060) | `1 + K` |
|-----|---------------|----------------------|---------------|-------------------|-----------------------------------------------|---------|
| 0 | 1,22 | 2,14 | 3,54 | 0,019 | 1 | 1 |
| 2 | 3,87 | 6,96 | 11,84 | 0,059 | 3,2 / 3,3 / 3,3 | 3 |
| 4 | 6,07 | 10,98 | 18,56 | 0,093 | 5,0 / 5,1 / 5,2 | 5 |
| 8 | 10,63 | 19,46 | 32,58 | 0,162 | 8,7 / 9,1 / 9,2 | 9 |
| 16 | 20,59 | 39,18 | 63,10 | 0,314 | 16,9 / 18,3 / 17,8 | 17 |

- **Rozmiar problemu (czas rośnie z `G`).** Nachylenie prostej log-log (czas oceny względem liczby `cx`, 6 instancji
  na rodzinę; źródło: `sweep_agg.csv`, dopasowanie metodą najmniejszych kwadratów):

| `K` | QAOA 5080 / 5070L / 3060 | QFT 5080 / 5070L / 3060 |
|-----|--------------------------|-------------------------|
| 0 | 0,32 / 0,27 / 0,35 | 0,56 / 0,60 / 0,73 |
| 2 | 0,69 / 0,73 / 0,81 | 0,84 / 0,87 / 0,95 |
| 4 | 0,83 / 0,85 / 0,92 | 0,92 / 0,94 / 0,98 |
| 8 | 1,00 / 1,00 / 1,03 | 0,98 / 1,00 / 1,02 |
| 16 | 1,18 / 1,19 / 1,23 | 1,06 / 1,09 / 1,09 |

  Zgodnie z modelem (4.1, 4.6): dla `K = 8` nachylenie ok. 1,0 (praca liniowa w `G`). Dla małych `K` jest mniejsze, bo
  stały narzut (uruchomienie kernela, kopie host–device) stanowi większą część czasu – wyraźnie dla `K = 0` (kernel
  zachłanny 0,3–1,3 ms), tak jak w V3.0 (5.8). Dla QAOA przy `K = 16` nachylenie 1,18–1,23 przekracza 1:
  prawdopodobne wyjaśnienie (hipoteza, niesprawdzona osobno) – liczba SWAP-ów na bramkę rośnie z `n` (instancje QAOA
  mają `n = 8…26` na tym samym grafie 27-kubitowym, więc większe obwody wymagają dłuższych ścieżek), a `G` w modelu
  `O(G·D·…)` nie uwzględnia zmiennego `D_eff`. Nachylenia są podobne na wszystkich trzech kartach.
- **Koszt lookahead.** Dla `qft_n27` stosunek czasu oceny do `K = 0` jest bliski `1 + K` (3,2 / 5,0 / 8,7 / 16,9 na
  5080 wobec 3 / 5 / 9 / 17), czyli zgodny z członem `(1 + k)` w `O(G·D·Δ·(1+k))` (4.1); wyraźnie mniejszy dla
  `qaoa_n26` (2,6 / 3,6 / 5,9 / 9,8 na 5080, do 14,9 na 3060 dla `K = 16`), bo przy małym `G·D` stały narzut `K = 0`
  przykrywa część kosztu. Wykres: `lookahead_cost.png`.
- **Względne tempo kart jest stałe względem `K`**: czas oceny RTX 5080 : 5070 Laptop : 3060 = 1 : 1,8 : 3,0 dla `K >= 2`
  (`qft_n27`: 1,80–1,90 i 3,06; `K = 0`: 1,76 i 2,90; `qaoa_n26`, `K = 0`: 1,52 i 1,99). Różnica to kernel + kopie,
  a nie sam kernel (3060: PCIe gen3, laptop: łącze x8).
- **Czas całej generacji** (`qft_n27`, `mean_gen_time_s`, ms): `K = 0` 1,77 / 3,37 / 5,87; `K = 4` 6,65 / 12,27 / 20,95;
  `K = 16` 21,2 / 40,4 / 65,6 (5080 / 5070L / 3060). Dla `K = 0` operatory CPU (`ops_time_s`) to większość generacji;
  dla `K >= 4` dominuje ocena (wykres `size_gen_time.png`).
- **Rozrzut** po 3 powtórzeniach: odchylenie standardowe czasu oceny to mediana 0,3–0,9 % średniej (maks. 4–7 %),
  więc różnice między `K` i hostami wielokrotnie przekraczają szum.
- **V3.0 -> V3.1 (potwierdzenie)**: `qft_n27`, `K = 4`: 0,33 -> 0,093 µs na osobnika na RTX 5080 (3,5×); wynik `best`
  identyczny w obu przemiataniach w 234/234 krokach (zob. też 6.9 – odtwarzalność).

### 6.3 B2: populacja (faza `pop`, `qft_n12`, 30 generacji, 3 powt.)

Przepustowość `evals_per_s` [M ocen/s] (ostatnia generacja = średnia skumulowana; instancja `qft_n12`):

| `P` | 5080 `K=0` | 5070L `K=0` | 3060 `K=0` | 5080 `K=4` | 5070L `K=4` | 3060 `K=4` |
|-----|-----------|-------------|-----------|-----------|-------------|-----------|
| 4096 | 11,5 | 9,6 | 10,4 | 4,9 | 4,7 | 5,0 |
| 16 384 | 32,8 | 21,9 | 15,5 | 16,3 | 13,1 | 8,6 |
| 65 536 | 56,4 | 28,7 | 17,7 | 34,4 | 18,4 | 10,0 |
| 262 144 | **67,8** | 29,6 | **18,2** | 41,2 | **20,7** | **11,7** |
| 1 048 576 | 66,6 | **30,4** | 16,0 | **44,1** | 19,9 | 10,8 |
| 4 194 304 | 57,0 | 22,5 | 12,4 | 39,3 | 15,7 | 9,4 |

- **Maksimum przepustowości** (`K = 0` / `K = 4`): 5080 67,8 / 44,1; 5070 Laptop 30,4 / 20,7; 3060 18,2 / 11,7 M ocen/s,
  czyli 1 : 0,45 : 0,27 (`K = 0`) i 1 : 0,47 : 0,27 (`K = 4`). Zgadza się z przepustowością kampanii TTT (6.6: 68,6 / 29,0
  / 17,4 M/s dla `qft_n12`, `K = 0`).
- **Nasycenie.** Poniżej `P` ok. 16 384 czas oceny prawie nie zależy od `P` (5080, `K = 0`: 0,188 ms przy `P = 4096`,
  0,215 ms przy 16 384 – dominuje narzut uruchomienia i transferu); od `P = 262 144` czas oceny rośnie liniowo z `P`
  (4,19 M / 262 144 = 16×; zmierzone 14,4× na 5080, 18,0× na 3060 dla `K = 0`) – model `⌈P / W⌉` (4.2). Szczyt
  przepustowości leży przy 0,26–1 M, a przy 4 M przepustowość maleje o 11–32 % względem szczytu, bo operatory CPU kosztują więcej na
  osobnika (5080: 8,4 ns/osobnik przy `P = 262 144`, 12,1 ns przy 4 M; wzrost zbioru roboczego poza pamięć podręczną
  to hipoteza); `K = 4` ma szczyt na 5080 dopiero przy 1 M.
- **Wąskie gardło zależy od `K`** (`P = 262 144`): udział oceny w generacji dla `K = 0` to 35 % (5080), 25 % (5070L),
  26 % (3060) – reszta to operatory CPU; dla `K = 4`: 58 % / 56 % / 54 %. Przy `K = 0` przepustowość wyznacza więc
  CPU hosta (stąd 1 : 0,45 : 0,27 odpowiada raczej stosunkowi jednowątkowej prędkości i liczby rdzeni niż mocy GPU; czas
  `ops_time_s` na osobnika przy 1 wątku: 143 ns (9950X3D), 172 ns (i7-14650HX), 294 ns (i5-10400)).
- **Reguła TDR nie zadziałała nigdy**: maksymalny czas jednej oceny w całym przemiataniu to 0,178 s (3060, `K = 4`,
  `P = 4 194 304`) < 1,0 s.
- Wykresy: `pop_throughput.png`, `pop_memory.png`.

### 6.4 B3: wątki OpenMP (faza `threads`, `qft_n12`, `P = 262 144`, `K = 0`, 3 powt.)

Czas operatorów CPU `ops_time_s` [ms], przyspieszenie S i efektywność E = S / (liczba wątków); wiersz „wszystkie” =
`--threads 0` = wszystkie rdzenie logiczne (32 / 12 / 24). Źródło: `threads_speedup.csv`.

| Wątki | 5080 (noc): ms, S / E | 5080 (popołudnie, V3.1): S / E | 3060 (i5-10400): ms, S / E | 5070L (i7-14650HX): ms, S / E |
|-------|-----------------------|--------------------------------|----------------------------|-------------------------------|
| 1 | 37,49; 1,00 / 1,00 | 1,00 / 1,00 | 76,99; 1,00 / 1,00 | 45,20; 1,00 / 1,00 |
| 2 | 18,85; 1,99 / 0,99 | 1,99 / 0,99 | 38,95; 1,98 / 0,99 | 25,77; 1,75 / 0,88 |
| 4 | 9,72; 3,86 / 0,96 | 3,89 / 0,97 | 20,28; 3,80 / 0,95 | 15,32; 2,95 / 0,74 |
| 8 | 5,75; 6,52 / 0,82 | 7,54 / 0,94 | 13,71; 5,61 / 0,70 | 9,91; 4,56 / 0,57 |
| 16 | 3,46; 10,82 / 0,68 | 11,12 / 0,69 | 13,66; 5,64 / 0,35 (16 > 12 wątków) | 7,53; 6,00 / 0,38 |
| wszystkie | 2,15 (32); 17,45 / 0,55 | 17,33 / 0,54 | 9,77 (12); 7,88 / 0,66 | 5,98 (24); 7,55 / 0,31 |

- **Powtarzalność między sesjami (AMG-NORTH).** Węzeł powtórzył lokalne przemiatanie w nocy (nadpisało ono
  `results/m4/sweep/AMG-NORTH`; popołudniowe V3.1 jest w `results/m4/v3.1/sweep-AMG-NORTH`). Wątki 1, 2, 4, 16 i
  „wszystkie” zgadzają się w 1–3 %; tylko 8 wątków różni się (S 6,52 vs 7,54, E 0,82 vs 0,94). Wartości 19,3 / 0,60
  (32 wątki) z sekcji 5.8 pochodzą z V3.0, nie z popołudniowego V3.1 (17,3 / 0,54). Raportujemy obie sesje; rozrzut
  rzędu 10 % na jednym punkcie to zmienność sesji (zegary, obciążenie tła), nie efekt kodu (kod operatorów bez zmian).
- **RTX 3060 / i5-10400 (6 rdzeni, 12 wątków).** E >= 0,95 do 4 wątków, 0,70 przy 8 (powyżej liczby rdzeni
  fizycznych zaczyna się SMT), 0,66 przy 12; 16 wątków to **nadsubskrypcja** (więcej niż 12 wątków logicznych):
  S spada z 7,88 do 5,64 – zmierzony koszt nadsubskrypcji OpenMP.
- **Laptop (i7-14650HX, rdzenie P i E, turbo).** Najgorsza efektywność już przy 2–4 wątkach (0,88 / 0,74): pojedynczy
  wątek korzysta z najwyższego zegara turbo (czas 1 wątku 45,2 ms wobec 37,5 ms na 9950X3D), a dodatkowe wątki trafiają
  na wolniejsze rdzenie E i obniżają zegar; domyślny `schedule` OpenMP nie wyrównuje tempa rdzeni (hipotezy, bez
  pomiaru częstotliwości rdzeni). S dla wszystkich 24 wątków to tylko 7,55.
- Zgodnie z 4.3/4.6 przyspieszenie jest poniżej liniowego (sekwencyjny elityzm, statystyki, imigranci; pamięć;
  SMT). Wykres: `threads_speedup.png`.

### 6.5 Weryfikacja modelu złożoności i pamięci (podsumowanie)

| Przewidywanie (sekcja) | Wynik | Zgodność |
|------------------------|-------|----------|
| czas oceny liniowy w `G` (4.1, 4.6) | nachylenie log-log 0,98–1,00 (`K = 8`), 0,83–1,06 (`K` 4…16); mniejsze dla `K = 0` (narzut) | tak, z zastrzeżeniem narzutu stałego |
| koszt lookahead `∝ (1 + k)` (4.1) | `qft_n27`: 3,2 / 5,0 / 8,7 / 16,9 wobec 3 / 5 / 9 / 17 | tak (do 8 %) |
| czas oceny liniowy w `P` powyżej nasycenia (4.2) | 14,4–18,0× przy 16× większym `P` | tak |
| nasycenie przy małym `P` (4.2) | czas prawie stały poniżej `P` ok. 16 384 | tak |
| pamięć GPU `P·n + 4P + 2n² + n·Δ + 2G` (4.5) | różnica 0 B we wszystkich 540 krokach `size` (3 hosty, `G` = 24…702) i 36 krokach `pop` na host (`P` 4096…4 194 304, `G = 132`) oraz w przebiegach TTT (poniżej) | dokładnie |
| pamięć hosta `2n + 8 = 62 B` na osobnika + stała (4.5) | regresja liniowa: 61,99 / 61,96 / 62,01 B na osobnika; wyraz wolny 122,1 / 126,9 / 134,8 MB (5080 / 3060 / 5070L) | tak; stała zależy od hosta (kontekst CUDA, OpenMP, sterownik) |
| przyspieszenie wątków poniżej liniowego (4.3) | E 0,55 / 0,66 / 0,31 dla wszystkich wątków | tak |

Sprawdzenie wzoru na GPU dla populacji z `data/cluster.json` (`n = 27`, `n·Δ = 81`, `2n² = 1458`; `G` = liczba `cx`):

| Karta, `P` | `P·(n+4)` | + `2n² + n·Δ` | + `2G` | przewidywanie | zmierzone `gpu_alloc_bytes` |
|------------|-----------|---------------|-------|---------------|-----------------------------|
| 5080, 262 144 | 8 126 464 | 1539 | `qft_n12` 264 | 8 128 267 | 8 128 267 (TTT V3, `qft_n12`) |
| 5080, 262 144 | 8 126 464 | 1539 | `qaoa_n16` 96 | 8 128 099 | 8 128 099 (min. w kampanii V3) |
| 5080, 262 144 | 8 126 464 | 1539 | `qft_n20` 760 | 8 128 763 | 8 128 763 (maks. w kampanii V3) |
| 3060, 131 072 | 4 063 232 | 1539 | `qft_n12` 264 | 4 065 035 | 4 065 035 (`rtx3060`) |
| 3060, 131 072 | 4 063 232 | 1539 | `qaoa_n16` 96 | 4 064 867 | 4 064 867 |
| 5070L, 65 536 | 2 031 616 | 1539 | `qft_n12` 264 | 2 033 419 | 2 033 419 (`rtx5070`) |
| 5070L, 65 536 | 2 031 616 | 1539 | `qaoa_n16` 96 | 2 033 251 | 2 033 251 |

### 6.6 B5: skalowanie 1 węzeł -> system i porównanie kart (TTT, 120 s, 10 powtórzeń, 4 instancje × 3 progi)

**Definicje (z `python/qmap/experiments.py`, `aggregate_runs`).** TTT liczony od wyjścia z bariery, minimum po rangach;
mediana jest cenzurowana (dolna mediana z `n = 10`: ⌈0,5·10⌉ = 5. najmniejsza wartość, przebieg bez sukcesu = +∞, więc
**przy 5/10 sukcesach mediana jest największym czasem z udanych przebiegów**, a przy < 5 sukcesach jest nieokreślona
„–”). `speedup` = mediana TTT konfiguracji bazowej `rtx5080` / mediana TTT konfiguracji. `efficiency` = `speedup /
(throughput / throughput_bazowej)`, gdzie `throughput` = suma po rangach ze średnich `evals_per_s` z plików `run_r*.csv`
(średnia po przebiegach danej instancji) – to efektywność względem **zmierzonej mocy obliczeniowej** (Alba), a nie
względem liczby węzłów. Dla konfiguracji 3-węzłowej `throughput / throughput_bazowej` = 1,62–1,68 (zob. niżej), więc
`efficiency` = `speedup / 1,65`; względem liczby węzłów (`speedup / 3`) średnia geometryczna wynosi 0,89 (poniżej).

**Konfiguracje i moc.** Throughput [M ocen/s] (średnia po 10 przebiegach; `K = 0`):

| Konfiguracja | qaoa_n16 | qaoa_n24 | qft_n12 | qft_n20 | stosunek do 5080 |
|--------------|----------|----------|---------|---------|------------------|
| 5080 | 73,4 | 70,9 | 68,6 | 53,2 | 1,00 |
| 3060 (pop 131 072) | 17,6 | 17,9 | 17,4 | 14,4 | 0,24–0,27 |
| 5070L (pop 65 536) | 33,0 | 31,7 | 29,0 | 23,0 | 0,42–0,45 |
| 5080 + 3060 | 94,2 | 88,0 | 85,7 | 68,4 | 1,24–1,28 |
| 5080 + 5070L | 100,8 | 100,5 | 94,1 | 77,3 | 1,37–1,45 |
| 5080 + 5070L + 3060 | 122,1 | 119,0 | 113,5 | 86,1 | 1,62–1,68 |

Trzy karty dają tylko ok. 1,65× mocy samej 5080 (RTX 5070L ok. 0,43, RTX 3060 ok. 0,26 mocy 5080), więc idealne
przyspieszenie ważone mocą wynosi ok. 1,65.

**Mediana TTT [s] (liczba sukcesów z 10)**; cel = liczba SWAP-ów `T_ε = ⌈(1+ε)·B⌉`:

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

**Przyspieszenie S / efektywność E względem 1 węzła (5080)**:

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

Podsumowanie (średnia geometryczna po komórkach z określoną medianą; 11 z 12 komórek – `qft_n20`, ε = 0,02 odpada
we wszystkich konfiguracjach):

| Konfiguracja | S (ε 0,10 / 0,05 / 0,02) | S ogółem | E ogółem | komórek z E > 1 | komórek z S < 1 |
|--------------|--------------------------|----------|----------|-----------------|-----------------|
| 5080 + 3060 | 1,56 / 1,31 / 1,66 (4 / 4 / 3 komórki) | 1,49 | 1,18 | 5 z 11 | 2 |
| 5080 + 5070L | 2,21 / 1,17 / 0,79 (4 / 4 / 3 komórki) | 1,32 | 0,95 | 6 z 11 | 3 |
| 3 węzły | 2,87 / 2,09 / 3,35 (4 / 4 / 3 komórki) | **2,67** | **1,61** | 9 z 11 | **0** |

Odsetek sukcesów (suma po 12 komórkach × 10 przebiegów = 120): 5080 – 95; 5080+3060 – 102; 5080+5070L – 101;
3 węzły – 100.

- **Wniosek.** Cały system (3 węzły) skraca medianę TTT 2,7× względem samej RTX 5080 (S = 2,67, względem mocy E = 1,61,
  względem liczby węzłów 0,89) i jako jedyna konfiguracja nie jest nigdzie wolniejsza od bazowej (S >= 1,16 we
  wszystkich 11 komórkach). Dwuwęzłowe konfiguracje mają komórki wolniejsze od bazy (S < 1: 2 dla +3060, 3 dla +5070L).
  Najsłabsza komórka 3 węzłów: `qaoa_n24`, ε = 0,02 (S = 1,16, E = 0,69).
- **Dlaczego E > 1 (superliniowe).** TTT to metryka przeszukiwania stochastycznego, nie czas stałej pracy: wyspy z
  różnymi populacjami i ziarnami (model wyspowy z migracją `adaptiveB`/`all`) zwiększają różnorodność i szansę, że
  jedna z wysp szybko trafi w próg, a migracja rozprowadza wynik; to samo `speedup/throughput` mierzy więc zarazem
  moc i „jakość poszukiwań”. Nie wynika z błędu pomiaru – S rośnie również tam, gdzie moc wzrasta o 1,25–1,4×.
  Dodatkowo słabsze wyspy mają mniejsze populacje (65 536 / 131 072 wobec 262 144), a w TTT mniejsza populacja
  daje więcej generacji na sekundę (hipoteza: szybsza zbieżność przy niskich progach), zob. porównanie kart niżej.
  E > 1 nie należy czytać jako „idealne skalowanie”; to metryka względem zmierzonej mocy, a zwiększenie liczby wysp
  zmienia sam algorytm.
- **Komórki zaszumione (mało sukcesów, 10 powtórzeń).** `qft_n20`, ε = 0,02: 0–4 sukcesy, mediana nieokreślona (cel 668
  to 2% od `B = 654`, osiągany rzadko; 5080: 1/10). Przy 5/10 sukcesach mediana to największy z udanych czasów, dlatego np.
  `qaoa_n24` +5070L: 81,4 s (5/10) przy Q1 8,2 s (rozkład dwumodalny: przebieg albo trafia szybko, albo utyka – zob.
  dziennik, 2026-11-22), `qaoa_n24` ε = 0,05, +5070L: 74,7 s (6/10) – stąd S = 0,09–0,10 przy braku powtórzenia dla
  3 węzłów (6,52 s i 3,53 s). Niewielka zmiana jednego przebiegu przesuwa takie mediany o rząd wielkości; wniosków nie
  opieramy na pojedynczych komórkach. Komórki z czasami < 1 s (`qft_n12`, ε = 0,10: 0,07–0,13 s) to kilka generacji, więc
  rozdzielczość pomiaru (czas generacji, start) jest porównywalna z wartością.
- **Przepustowość.** 3 węzły: 1,62–1,68× mocy 5080 (tabela wyżej); narzut komunikacji pomijalny (6.7), więc sumowanie
  przepustowości wysp odpowiada rzeczywistej mocy.

**Porównanie typów GPU (konfiguracje jednowęzłowe, populacje różne – tabela jest zmieszana z rozmiarem populacji;
porównanie przy jednej populacji i wnioski: 6.6a).** Mediana TTT [s] (sukcesy), z tą samą liczbą powtórzeń i progami:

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

- Moc (przepustowość): 5080 : 5070L : 3060 = 1 : 0,43 : 0,26 (tabela mocy wyżej; `K = 0` przemiatanie: 1 : 0,45 : 0,27).
- Mediana TTT względem 5080 (średnia geometryczna S): 5070L 0,52 (11 komórek), 3060 0,33 (10 komórek); odpowiadające
  E (względem mocy): 1,18 i 1,31, w 6 / 8 komórkach E > 1. Słabsze karty są więc wolniejsze, ale **mniej, niż wynika z
  mocy** (przy różnych populacjach; po wyrównaniu populacji różnica znika, 6.6a); w kilku komórkach laptop bije 5080 (`qaoa_n24` ε 0,10: 3,91 vs 4,73 s; `qft_n20` ε 0,10 i 0,05: 0,87 vs
  0,97 s i 8,9 vs 12,9 s).
- **Zmienna zakłócająca – rozmiar populacji.** Populacje różnią się wg `data/cluster.json` (dobrane w iteracji I do
  karty): 5080 – 262 144, 3060 – 131 072, 5070L – 65 536. Różnica `gpu_alloc_bytes` między hostami (np. `qft_n12`:
  3060 4 065 035 B, 5070L 2 033 419 B, 5080 8 128 267 B) wynika wyłącznie z `P`, nie z modelu pamięci. Porównanie
  „typ GPU” miesza więc kartę z populacją. Rozdziela je kampania kontrolna z równą populacją `P = 65 536` (6.6a):
  tam E ≈ 1,00, czyli anomalie powyżej wynikają z populacji, nie z typu karty.
- Uwaga: 5070L, `qaoa_n16`, ε 0,05 i 0,02 mają tę samą medianę 96,1 s, bo przy 5/10 sukcesach mediana to największy z
  udanych czasów (jeden i ten sam przebieg dla obu progów).
- Wykresy ECDF: `results/m4/plots-v2/ttt_ecdf_<instancja>_eps<ε>.png` (12 wykresów, wszystkie konfiguracje).

**Zastrzeżenie o wersji pliku wykonywalnego.** Przebiegi `rtx5080`, `rtx5080+rtx3060`, `rtx5080+rtx5070`,
`rtx5080+rtx5070+rtx3060` w `results/runs-v2` wykonano wcześniej binarką V2 (`summary.json` nie ma kluczy
`peak_rss_bytes`, `lookahead` itd.; 160 przebiegów), a `rtx3060` i `rtx5070` tej nocy binarką V3.1 z `K = 0` (80
przebiegów; w `summary.json` `lookahead = 0`, wątki 12 / 24, populacje 131 072 / 65 536). Dla `K = 0` router jest zachłanny
i wynik co do bitu taki sam (test `K = 0` ≡ zachłanny), więc routing jest identyczny; sesje (zegary, temperatura,
obciążenie tła, zwłaszcza laptopa) i ziarna jak w kampanii (ziarno = numer powtórzenia) to jedyne różnice, ale
porównanie nie jest sparowane w obrębie jednej sesji. Wszystkie 240 przebiegów `valid`
(`validate.json`).

### 6.6a Kontrola: równa populacja (P = 65 536)

**Cel.** Rozdzielić typ karty od rozmiaru populacji (6.6: 5080 – 262 144, 3060 – 131 072, 5070L – 65 536). Kampania
kontrolna: wszystkie karty z `P = 65 536`, `K = 0`, jeden węzeł na konfigurację, te same cele z pilotażu co w `runs-v2`,
10 powtórzeń × 4 instancje × 3 progi, limit 120 s.

**Metodyka.**

- Plany: kopia `data/cluster.json` z `pop = 65536` dla każdego hosta, a potem
  ```powershell
  uv run python -m qmap.experiments plan --cluster <kopia cluster.json z pop 65536> --targets-from results/pilot/targets.csv --configs rtx5080 --reps 10 --max-time 120 --out results/runs-eqpop --script run_eqpop_rtx5080.ps1
  uv run python -m qmap.experiments plan --cluster <kopia cluster.json z pop 65536> --targets-from results/pilot/targets.csv --configs rtx3060 --reps 10 --max-time 120 --out results/runs-eqpop --script run_eqpop_rtx3060.ps1
  ```
- Uruchomienie 2026-12-14 (popołudnie), binarka z `main` `d1f8a10` (V3.1, `K = 0`), obie konfiguracje równolegle na
  różnych maszynach (`run_eqpop_rtx5080.ps1` na AMG-NORTH, `run_eqpop_rtx3060.ps1` na PS04).
- `results/runs-eqpop/rtx5070` to kopia przebiegów nocnych `runs-v2/rtx5070` (już `P = 65 536`, ta sama binarka); nie
  powtarzano ich.
- Wszystkie 120 przebiegów `valid`. Agregacja: `results/m4/agg-eqpop/aggregate.csv` (`speedup`, `efficiency` względem
  `rtx5080` z tej samej kampanii, definicje jak w 6.6); wykresy: `results/m4/plots-eqpop/`.

**Przepustowość [M ocen/s], `P = 65 536`** (średnia po 10 przebiegach):

| Karta | qaoa_n16 | qaoa_n24 | qft_n12 | qft_n20 | średnia | stosunek do 5080 |
|-------|----------|----------|---------|---------|---------|------------------|
| 5080 | 69,2 | 67,9 | 63,2 | 47,9 | 62,0 | 1,00 |
| 5070L | 33,0 | 31,7 | 29,0 | 23,0 | 29,2 | 0,471 |
| 3060 | 16,0 | 17,1 | 17,1 | 14,5 | 16,2 | 0,261 |

(5080 przy `P = 262 144` w 6.6: 53,2–73,4, średnia 66,5; patrz uwaga niżej.)

**Mediana TTT [s] (sukcesy z 10), S i E względem 5080 przy `P = 65 536`.** „–” = mediana nieokreślona (< 5 sukcesów).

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

Podsumowanie (średnia geometryczna po komórkach z określonym S):

| Karta | komórek | S | E | zakres E | komórek z E > 1 | komórek z S < 1 | sukcesy (z 120) |
|-------|---------|---|---|----------|-----------------|-----------------|-----------------|
| 5070L | 11 | 0,472 | 1,003 | 0,81–1,09 | 8 | 11 | 87 |
| 3060 | 9 | 0,268 | 1,006 | 0,84–1,16 | 5 | 9 | 79 |
| (5080) | – | 1 | 1 | – | – | – | 93 |

Stosunek przepustowości (0,471 i 0,261) niemal pokrywa się z geometryczną średnią S (0,472 i 0,268).

- **Wniosek.** Przy równej populacji TTT skaluje się z przepustowością karty prawie dokładnie: E ≈ 1,00 (5070L 1,003,
  3060 1,006), S ≈ stosunek mocy (0,47 / 0,27). Poprzednie anomalie – laptop bijący 5080 w niektórych komórkach oraz S 0,52 /
  0,33 przy stosunku mocy 0,43 / 0,26 (E 1,18 / 1,31, 6.6) – wynikały z **różnych populacji** (262 144 / 131 072 / 65 536),
  a nie z typu karty. Rozmiar populacji jest zmienną zakłócającą, typ GPU już nie.
- **Większa populacja nie jest lepsza na jednostkę czasu.** Dla tych celów `P = 262 144` na 5080 nie daje krótszego TTT niż
  `P = 65 536`: 5080 z `P = 65 536` (ta kampania) vs 5080 z `P = 262 144` (`agg-v2`) – mediana TTT mniejsza w 6 z 11
  komórek z określoną medianą, średnia geometryczna stosunku 0,91 (czyli o ok. 9 % krótsza). Dla QFT jest wyraźnie krótsza
  (`qft_n20` ε 0,05: 4,21 vs 12,9 s; ε 0,10: 0,40 vs 0,97 s; `qft_n12` 0,08 / 0,37 / 1,95 vs 0,13 / 0,65 / 2,76 s;
  `qaoa_n24` ε 0,10: 1,99 vs 4,73 s), a dla `qaoa_n16` i `qaoa_n24` (ε 0,05 i 0,02) dłuższa lub zbliżona
  (`qaoa_n16` ε 0,05: 46,1 vs 6,23 s przy 7 vs 8 sukcesach, `qaoa_n24` ε 0,02: 14,1 vs 7,58 s). Przepustowość 5080 przy
  `P = 65 536` jest tylko ok. 7 % niższa (qft_n12 63,2 vs 68,6; qft_n20 47,9 vs 53,2 M/s; mniejsza populacja = mniejsze
  obłożenie GPU), więc krótszy TTT to efekt mniejszej populacji (więcej generacji na sekundę), a nie szybszej karty.
  Uwaga: przebiegi `agg-v2` dla 5080 wykonano binarką V2 (6.6), a kontrolne binarką V3.1, więc to porównanie ma także
  zmienność sesji i binarki (dla `K = 0` wynik algorytmu identyczny).
- **Komórki zaszumione.** `qft_n20`, ε = 0,02: 1/10 sukcesów na każdej karcie, mediana nieokreślona. `qaoa_n16`
  ε 0,05 i 0,02: tylko 2–3 sukcesy na 3060 (nieokreślone), a na 5080 i 5070L mediany mają 5–7 sukcesów i są bardzo
  niestabilne (46,1 s na 5080 przy 7/10 vs 6,23 s w `agg-v2`; to samo 96,1 s dla 5070L w obu progach, bo jest to największy z
  udanych czasów przy 5 sukcesach). Wartości E w tych komórkach (1,00) nie niosą informacji. Wnioski opieramy na średniej
  geometrycznej po wszystkich komórkach i na przepustowości, nie na pojedynczych medianach.
- **Zastrzeżenie o sesjach.** Przebiegi 5070L pochodzą z nocnej sesji 2026-12-13/14, a 5080 i 3060 z popołudnia
  2026-12-14 (równolegle na dwóch maszynach); nie są sparowane w jednej sesji. Laptop ma ograniczenie mocy (6.10), co mogło
  wpłynąć na jego przepustowość i TTT.
- Wykresy ECDF: `results/m4/plots-eqpop/ttt_ecdf_<instancja>_eps<ε>.png` (12 wykresów; 3 karty). Do sprawozdania:
  `ttt_ecdf_qaoa_n24_eps0.10.png` (10/10, 10/10 i 9/10 sukcesów, wyraźnie rozdzielone krzywe) lub
  `ttt_ecdf_qft_n20_eps0.05.png` (9/10 sukcesów na każdej karcie).

### 6.7 B4: pamięć i sieć

| Wielkość | Wartość | Źródło |
|----------|---------|--------|
| VRAM (`gpu_alloc_bytes`), rank 0 (5080, `P = 262 144`) | 8,13 MB (8 128 099–8 128 763 B zależnie od instancji) – zgodne z modelem 4.5 co do bajta | `results/m4/agg-v3-k*/resources.csv` |
| VRAM, 3060 / 5070L (TTT) | 4,06 MB / 2,03 MB | `results/m4/agg-v2/resources.csv` |
| VRAM przy `P = 4 194 304` | 130,0 MB (130 025 227 B) – ułamek procenta pamięci każdej z kart | `sweep.csv` |
| RSS hosta (`peak_rss_bytes`) | rank 0 (V3): 138,3–139,4 MB; 3060: 135,0 MB; 5070L: 138,9 MB | `summary.json`, `resources.csv` |
| RSS przy `P = 4 194 304` | 382 MB (5080) / 387 MB (3060) / 395 MB (5070L) | `sweep.csv` |
| migracja, wysyłanie na rank 0 | 11,8–14,0 B/s (średnie po 10 przebiegach, `K = 4`); po wszystkich 12 komórkach (`K` 0/2/4 × instancje): 11,3–16,4 B/s; pojedyncze przebiegi 8,8–23,8 B/s | `resources.csv`, `summary.json` |
| migracja, odbiór na rank 0 | 10,7–13,5 B/s (`K = 4`); 10,7–15,2 B/s po wszystkich komórkach | j.w. |
| liczba migracji | rank 0 wysłał w przykładowym przebiegu 1488 B = 48 wiadomości po 31 B (`n + 4`) w 120 s | `results/runs-v3-k4/.../qaoa_n16/target-1/rep1/summary.json` |
| konfiguracje jednowęzłowe | 0 B/s (brak migracji) | `resources.csv` |

- **Sieć.** Rank 0 wysyła ok. 12–16 B/s, więc cały system (3 wyspy, topologia `all`, symetrycznie) rzędu 40–50 B/s, a
  łącze to 1 Gbps (125 MB/s): ułamek rzędu 10⁻⁷ pojemności. Komunikacja migracji jest pomijalna i przepustowość systemu
  skaluje się dodatnio sumą mocy wysp (6.6). Uwaga: pomiar dotyczy wyłącznie rank 0 (jedyny `summary.json` z tymi
  polami); zakładamy, że pozostałe wyspy wysyłają porównywalnie, bo mają ten sam protokół (liczniki rang 1 i 2 są w
  logach `run_r1.csv`, `run_r2.csv`: np. 68 i 48 wysłanych migrantów w przykładowym przebiegu).
- **Pamięć.** Zarówno VRAM (wzór dokładny), jak i RSS (62 B na osobnika + stała 122–135 MB) mają zapas wielu rzędów
  wielkości względem pojemności kart i RAM; pamięć nie ogranicza pracy dla badanych `P` (do 4 M) i `G` (do 702 `cx`).
  Pamięć współdzielona na blok (`qft_n27`: 16 984 B) – jak w 4.5, ogranicza `G` do ok. 16 780.
- Przykładowa wartość `gpu_mem_used_bytes` z `summary.json` (rank 0, V3, `qaoa_n16`): 1,36 GB – to zajętość całego
  procesu na karcie (kontekst CUDA, sterownik), nie model alokacji kernela.

### 6.8 B6: jakość V3 (3 węzły, 4 instancje × 10 ziaren × 120 s, `--target -1`, wszystkie 120 przebiegów `valid`)

Liczba SWAP-ów najlepszego rozwiązania po 120 s: min / mediana / maks. po 10 ziarnach; SABRE: min / mediana (z
`results/baseline/sabre.csv`, 10 ziaren Qiskit na instancję):

| Instancja | SABRE min / med. | `K = 0` | `K = 2` | `K = 4` |
|-----------|------------------|---------|---------|---------|
| qaoa_n16 | 19 / 20 | 25 / 27 / 32 | 22 / 23,5 / 26 | 20 / 22 / 27 |
| qaoa_n24 | 35 / 41 | 44 / 51,5 / 57 | 41 / 44 / 49 | 39 / 44,5 / 50 |
| qft_n12 | 51 / 53 | 150 / 150 / 154 | 55 / 55 / 55 | 54 / 54 / 54 |
| qft_n20 | 170 / 177 | 664 / 671,5 / 693 | 172 / 173 / 174 | 171 / 171,5 / 174 |

Stosunek GA / SABRE-min najlepszego wyniku (`results/m4/agg-v3-k*/quality.csv`) oraz mediany / mediany SABRE:

| Instancja | `K = 0`: min / mediana | `K = 2`: min / mediana | `K = 4`: min / mediana |
|-----------|------------------------|------------------------|------------------------|
| qaoa_n16 | 1,32 / 1,35 | 1,16 / 1,18 | 1,05 / 1,10 |
| qaoa_n24 | 1,26 / 1,26 | 1,17 / 1,07 | 1,11 / 1,09 |
| qft_n12 | 2,94 / 2,83 | 1,08 / 1,04 | 1,06 / 1,02 |
| qft_n20 | 3,91 / 3,79 | 1,01 / 0,98 | 1,01 / 0,97 |

Liczba ocen w 120 s (`evals` w `summary.json` = suma po 3 rangach; średnia po 10 przebiegach, miliardy; w nawiasie
udział względem `K = 0`) – koszt lookahead:

| Instancja | `K = 0` | `K = 2` | `K = 4` |
|-----------|---------|---------|---------|
| qaoa_n16 | 13,57 (113 M/s) | 11,42 (0,84) | 10,27 (0,76; 86 M/s) |
| qaoa_n24 | 13,30 | 10,32 (0,78) | 8,44 (0,64; 70 M/s) |
| qft_n12 | 13,23 | 10,71 (0,81) | 9,04 (0,68; 75 M/s) |
| qft_n20 | 10,85 (90 M/s) | 6,40 (0,59) | 4,74 (0,44; 40 M/s) |

- **Lookahead zamyka lukę do SABRE.** Najlepszy wynik GA względem SABRE-min: `qft_n20` 3,91× (`K = 0`) -> 1,01× (171 vs
  170 SWAP-ów), `qft_n12` 2,94× -> 1,06×, `qaoa_n16` 1,32× -> 1,05×, `qaoa_n24` 1,26× -> 1,11×. Luka QFT zamknięta niemal
  w całości (150 -> 54, 664 -> 171). Różnice `K = 0` vs `K = 2` i `K = 4` istotne (Mann–Whitney, dwustronny, po 10
  ziaren: p = 4·10⁻⁵…4·10⁻³ dla wszystkich 4 instancji).
- **Czy GA bije SABRE?** Nie w minimum (żaden z 120 przebiegów nie dał mniej SWAP-ów niż SABRE-min; najbliżej `qft_n20`
  171 vs 170 i `qaoa_n16` 20 vs 19). Względem mediany SABRE: `qft_n20` 10/10 przebiegów (`K = 2` i `K = 4`) <= mediany SABRE (177),
  mediana `K = 4` 171,5 < 177; `qaoa_n16` `K = 4`: 3/10 <= 20, `qaoa_n24` `K = 4`: 3/10 <= 41 (`K = 2`: 1/10). Dla `qft_n12`
  mediana GA (54) jest **gorsza** od mediany SABRE (53) i od SABRE-min (51) o 1–3 SWAP-y. Sformułowanie „mediana `K = 4`
  lepsza od SABRE dla QFT” jest więc prawdziwe tylko dla `qft_n20`, nie dla `qft_n12`.
- **`K = 2` vs `K = 4`.** `K = 4` ma niższą medianę w 3 z 4 instancji; wyjątek `qaoa_n24` (44 vs 44,5;
  różnica nieistotna, p = 0,84); istotnie lepszy dla QFT (`qft_n12` 54 vs 55, `qft_n20` 171,5 vs 173; p = 2·10⁻⁵ i 0,011),
  dla QAOA różnica niewyraźna (`qaoa_n16` p = 0,12). Koszt: `K = 4` wykonuje 0,64× ocen `K = 0` (`K = 2`: 0,76×), a mimo to
  nie jest gorszy – jakość wygrywa z liczbą ocen. Głębsze `K = 8, 16` były w przemiataniu 5.8 gorsze (`qft_n27`: 438 i 476 wobec
  352 przy `K = 4`; `qaoa_n26`: 66, 64 wobec 68 – dla QAOA głębsze okno jest nieznacznie lepsze po 30 generacjach, zob. 5.8; nie
  testowane w kampanii 120 s). **Rekomendacja: `K = 4`** (domyślnie dla V3), `K = 2` prawie tak dobry i tańszy.
- **Plateau QFT.** Dla `qft_n12` wszystkie 10 przebiegów daje dokładnie ten sam wynik (`K = 2`: 55 × 10, `K = 4`: 54 × 10), a dla
  `qft_n20` rozrzut to 2–3 SWAP-y; GA zbiega do optimum funkcji celu routera przy danym `K`, a pozostała luka do SABRE
  (3–4 SWAP-y na `qft_n12`) to jakość samego routera (heurystyka okna), nie przeszukiwanie permutacji (hipoteza).
- **Rozrzut przebiegów** (odchylenie std. SWAP): `K = 0`: 2,1 / 4,1 / 1,3 / 8,4; `K = 2`: 1,5 / 2,4 / 0 / 0,7; `K = 4`: 2,3 / 3,5 /
  0 / 0,95 (qaoa_n16, qaoa_n24, qft_n12, qft_n20).
- **Zastrzeżenia.** SABRE-min z 10 ziaren, GA min z 10 – minima porównujemy z ostrożnością (więcej ziaren po obu stronach mogłoby
  przesunąć minimum o 1 SWAP); `K = 0` w tym protokole (V3 `K = 0` ≡ V2 co do bitu) dał `qaoa_n24` 44–57 (mediana 51,5), a stary agregat V2
  (`results/m4/agg-v2/quality.csv`, najlepszy z całej kampanii V2) 50 – wyniki spójne. Jedno odchylenie: `qaoa_n24`, `K = 0` ma
  rozrzut liczby ocen 9 % (pozostałe komórki 0,3–1,7 %): jeden przebieg (`rep10`) wykonał 9,9 mld ocen wobec ok. 13,7 mld w pozostałych
  (przyczyna niewyjaśniona, prawdopodobnie obciążenie tła lub zegary jednego hosta w tym przebiegu).

### 6.9 Pokrycie wymagań M4

| Wymaganie M4 | Gdzie | Dane |
|--------------|-------|------|
| wpływ rozmiaru problemu na czas | 6.2 | `size_eval_time.png`, `size_gen_time.png`; nachylenia log-log; `sweep_agg.csv` |
| wpływ głębokości lookahead (koszt, jakość) | 6.2, 6.8 | `lookahead_cost.png`; kampania V3 |
| liczba jednostek obliczeniowych (węzły, wątki OpenMP) | 6.4, 6.6 | `threads_speedup.csv`; 1 -> 2 -> 3 węzły |
| typ jednostek (RTX 5080 / 5070 Laptop / 3060; CPU) | 6.1–6.6, 6.6a | 3 hosty; przepustowość, TTT osobno; kontrola przy równej populacji `P = 65 536` (`results/m4/agg-eqpop/aggregate.csv`, `plots-eqpop`) |
| czas | 6.2–6.4, 6.6, 6.8 | czas oceny, generacji, przepustowość, TTT, liczba ocen w 120 s |
| pamięć (RAM, VRAM) | 6.3, 6.5, 6.7 | `pop_memory.png`, `resources.csv`; weryfikacja wzoru 4.5 |
| sieć | 6.7 | `resources.csv` (migracja B/s), 31 B na wiadomość |
| skalowanie 1 węzeł -> cały system: przyspieszenie i efektywność | 6.6 | `results/m4/agg-v2/aggregate.csv` (`speedup`, `efficiency`) + definicja |
| złożoność czasowa i pamięciowa w RAM/PRAM + weryfikacja | sekcja 4, 6.5 | tabela zgodności |
| metodyka i zagrożenia trafności | sekcje 2, 6.10 | |
| odtwarzalność | sekcja 3 (polecenia), `scripts/night-m4.ps1`, commit `d1f8a10` | ziarna: numer powtórzenia (przemiatania, TTT) i 1–10 (V3); cele z `results/pilot/targets.csv` |

Odtwarzalność: wszystkie przemiatania i kampanie są wygenerowane poleceniami z 3.2–3.5 (`plan`, `sweep-node.ps1`,
`night-m4.ps1`); identyczność wyników V3.0 i V3.1 w 234/234 krokach (`best`) i V3.1 noc vs popołudnie (też 234/234 krokach
ten sam `best`) potwierdza determinizm; czasy zmieniają się o 1–4 % mediany (zakres kroków 0,77–1,28; przepustowość
`pop`, mediana 0,97–0,99).

### 6.10 Zagrożenia trafności i niespójności w danych

- **Przemiatania hostów uruchomione jednocześnie** (lokalnie plus dwa zdalne zadania `mpiexec`); sprzęt jest niezależny,
  ale procesy tła (zob. `top_cpu_start.txt` każdego hosta) nie są kontrolowane. Węzły nie komunikują się podczas przemiatania.
- **Czas przemiatania**: faktyczny czas 87 s (AMG-NORTH), ok. 3 min (PS04) i 2 min (laptop; `nvsmi.csv` 68 / 191 / 114 s),
  a nie 1–2 h z szacunku w sekcji 2; kroki mają po 30 generacji i `P = 65536`, więc większość trwa dziesiątki ms. Wniosek:
  przemiatanie można powtarzać tanio (np. więcej powtórzeń dla mniejszej wariancji niż 3).
- **Powtórzenia fazy `size`/`pop`/`threads`: tylko 3**; CV czasu oceny mediana < 1 %, ale pojedyncze punkty wątków
  różnią się między sesjami o ok. 10 % (8 wątków na 5080: S 6,52 vs 7,54).
- **Laptop**: SW power cap w połowie próbek aktywnych, zegar 1087–2767 MHz; łącze PCIe x8; `nvidia-smi` w próbce
  bezczynnej raportuje gen1/gen3 (stan oszczędzania). Wyniki laptopa są niższe i bardziej zmienne.
- **Brak sparowania sesji** w B5 (6.6): 160 przebiegów V2 z wcześniejszych sesji, 80 nowych tej nocy. Kampania kontrolna 6.6a: 5080 i 3060 z popołudnia 2026-12-14, 5070L z nocy (nie w jednej sesji).
- **Różne populacje na kartach** – w 6.6 porównanie typów GPU było zmieszane z rozmiarem populacji; **rozwiązane** kampanią kontrolną z `P = 65 536` (6.6a: E ≈ 1,00). Wnioski o typie karty opieramy na 6.6a, nie na tabeli typów GPU z 6.6.
- **Jeden przebieg `evals_per_s` jako średnia skumulowana**: porównywalna ze sobą, ale nie z chwilową przepustowością.
- **Statystyka TTT**: 10 powtórzeń; mediany przy 5/10 sukcesach i niżej niestabilne; nie podajemy przedziałów ufności ani testów
  dla TTT.
- **Rozbieżność z sekcją 5.8**: sekcja 5.8 podaje dla V3.0 przyspieszenie wątków 19,3 / 0,60 przy 32 wątkach; popołudniowe
  V3.1 – 17,3 / 0,54, nocne – 17,45 / 0,55. Różnica to zmienność sesji (5.9).
