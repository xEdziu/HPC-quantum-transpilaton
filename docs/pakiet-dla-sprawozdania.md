# Pakiet materiałów do sprawozdania (iteracje I–III)

Archiwum `pakiet_sprawozdanie.zip` zawiera wszystkie wyniki, wykresy i opisy wersji V0, V1 i V2. Surowe raporty Nsight
(`*.nsys-rep`, `*.ncu-rep`, `*.sqlite`, setki MB) zostają na AMG-NORTH; w archiwum są ich zestawienia CSV, wykresy i
zrzuty.

## Od czego zacząć

| Kolejność | Dokument | Do której sekcji sprawozdania |
|---|---|---|
| 1 | [sprawozdanie-iteracja-1.md](sprawozdanie-iteracja-1.md) | mapa sekcji sprawozdania → pliki (iteracja I, V0) |
| 2 | [profil-v0-dla-sprawozdania.md](profil-v0-dla-sprawozdania.md) | profil V0, zrzuty Nsight, diagnoza prowadząca do V1 |
| 3 | [wyniki-v1-dla-sprawozdania.md](wyniki-v1-dla-sprawozdania.md) | V1: kampania TTT, porównanie z V0, profil V1, wnioski |
| 4 | [wyniki-migracja-v1.md](wyniki-migracja-v1.md) | badanie migracji na V1 (sekcja 5) |
| 5 | [wyniki-v2-dla-sprawozdania.md](wyniki-v2-dla-sprawozdania.md) | V2: profil ncu/nsys, kampania TTT, porównanie z V1, uzasadnienie końca optymalizacji (sekcje 4–6) |
| 6 | [wyniki.md](wyniki.md) | dziennik iteracji z liczbami (V0, V1, V2) |
| 7 | [uzycie-ai.md](uzycie-ai.md) | ujawnienie użycia narzędzi AI (wymagane zasadami przedmiotu); szkic do uzupełnienia i podpisania |
| – | [protokol-eksperymentow.md](protokol-eksperymentow.md), [walidacja.md](walidacja.md), [profilowanie.md](profilowanie.md), [determinizm-qiskit.md](determinizm-qiskit.md), `adr/` | metodyka, decyzje projektowe |

## Zawartość archiwum

| Katalog / plik | Wersja | Zawartość |
|---|---|---|
| `docs/` | – | cała dokumentacja (PL), ADR |
| `results/figures/` | – | ilustracje (topologia, obwody, routing) i zrzuty Nsight Compute |
| `results/aggregate.csv`, `quality.csv`, `quality-agg/`, `pilot/targets.csv` | V0 | TTT, jakość względem SABRE, progi |
| `results/plots/` | V0 (+ porównanie) | ECDF TTT, zbieżność, benchmarki, profil, `compare_v0_v1*` |
| `results/bench/` | V0 | pomiary przepustowości, `nvidia-smi`, ping-pong MPI |
| `results/prof/` | V0 | zestawienia `nsys stats` (CSV), logi przebiegów profilowanych |
| `results/v1/` | V1 | `aggregate.csv`, `quality.csv` |
| `results/plots-v1/` | V1 | ECDF TTT, zbieżność, profil |
| `results/prof-v1/` | V1 | zestawienia `nsys stats` (CSV), logi przebiegów profilowanych |
| `results/plots-migration/` | V1 | porównanie wariantów migracji (CSV, wykresy) |
| `results/v2/` | V2 | `aggregate.csv`, `quality.csv` |
| `results/plots-v2/` | V2 | ECDF TTT, zbieżność, profil `nsys` i `ncu` |
| `results/prof-v2/` | V2 | zestawienia `nsys stats` (CSV), logi przebiegów profilowanych |
| `results/runs/rtx5080/qft_n12/rep1/` | V0 | przykładowy przebieg na 1 karcie |
| `results/runs-v1/rtx5080+rtx5070+rtx3060/qft_n12/rep1/` | V1 | przykładowy przebieg na 3 hostach |
| `results/runs-v2/rtx5080+rtx5070+rtx3060/qft_n12/rep1/` | V2 | przykładowy przebieg na 3 hostach |

## Utworzenie archiwum

W oknie uv, w katalogu repozytorium na AMG-NORTH:

```powershell
tar -a -cf pakiet_sprawozdanie.zip --exclude "*.nsys-rep" --exclude "*.ncu-rep" --exclude "*.sqlite" docs results\figures results\aggregate.csv results\quality.csv results\quality-agg results\pilot\targets.csv results\plots results\bench results\prof results\v1 results\plots-v1 results\prof-v1 results\plots-migration results\v2 results\plots-v2 results\prof-v2 results\runs\rtx5080\qft_n12\rep1 "results\runs-v1\rtx5080+rtx5070+rtx3060\qft_n12\rep1" "results\runs-v2\rtx5080+rtx5070+rtx3060\qft_n12\rep1"
```

`tar` (wbudowany w Windows) zachowuje ścieżki katalogów. `Compress-Archive` spłaszcza strukturę, więc pliki o tych
samych nazwach z V0, V1 i V2 nadpisałyby się nawzajem.
