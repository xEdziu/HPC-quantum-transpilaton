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

Szacunek czasu na jeden węzeł z parametrami domyślnymi: ok. 1–2 h (234 kroków po 2–3 s narzutu startu plus czas
generacji; najdłuższe są kroki z `K = 16`, największą populacją i 1 wątkiem). Dlatego `-timeout 14400` w `mpiexec`.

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

TODO.
