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

- **Stała liczba generacji.** Przemiatania (B1–B3) kończą się po `--generations 20` (limit czasu `--max-time 120` na
  krok); `--generations` podajemy zawsze jawnie (domyślnie `qmap_ga` robi 1000). Każdy krok to osobny proces `qmap_ga`
  (jedna wyspa, bez `mpiexec`).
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
| `size` | wszystkie 12 | 0, 2, 4, 8, 16 | 16384 | domyślnie | 180 |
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

### 3.5 Kampania jakości V3 (B6)

`K` wybieramy z przemiatania rozmiaru (B1): wartość, przy której koszt oceny jest akceptowalny, a router
najczęściej poprawia wynik. Wybór: **TODO (po B1)**; poniżej `<K>` jako symbol zastępczy.

```powershell
uv run python -m qmap.experiments plan --cluster data\cluster.json --configs rtx5080+rtx5070+rtx3060 --instances qft_n12 qft_n20 qaoa_n16 qaoa_n24 --target -1 --reps 10 --max-time 120 --lookahead <K> --out results/runs-v3 --script run_v3.ps1
.\run_v3.ps1
.\scripts\collect-results.ps1 -Cluster data\cluster.json -Path results\runs-v3
uv run python -m qmap.experiments aggregate --runs results\runs-v3 --out results\v3
```

`--target -1` oznacza przebieg do limitu czasu (jakość najlepszego SWAP przy stałym czasie); porównanie z `K = 0`
wymaga takiej samej kampanii z `--lookahead 0` lub danych V2 o tym samym limicie i konfiguracji.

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

TODO.

## 5. Wyniki

TODO.
