# Ujawnienie użycia narzędzi generatywnej AI

Zasady przedmiotu dopuszczają korzystanie z SI zgodnie z wytycznymi Wydziału Informatyki i Telekomunikacji
(https://wit.pwr.edu.pl/wydzial/jakosc_ksztalcenia/wytyczne-dot-narzedzigenai). Wymagają przy tym ujawnienia
użycia oraz zrozumienia i weryfikacji przedstawionych materiałów. Wytyczne wydziału każą podać, z jakich narzędzi
i w jakim celu korzystaliśmy. Ten dokument to robi.

> Szkic przygotowany z pomocą narzędzia AI. Autorzy projektu sprawdzają go, poprawiają i podpisują.
> Fragmenty w nawiasach kwadratowych uzupełniają autorzy.

## Narzędzia

| Narzędzie | Dostawca | Do czego |
|---|---|---|
| Claude Code (CLI, asystent programistyczny w terminalu) | Anthropic | praca z repozytorium: pisanie i zmiany kodu, dokumentacji, skryptów eksperymentów; analiza zapisanych wyników |
| Model Claude Opus (w Claude Code) | Anthropic | planowanie, główna implementacja, przeglądy kodu, analiza wyników i profili |
| Modele Claude Sonnet i Claude Haiku (podagenty w Claude Code) | Anthropic | wybrane etapy implementacji (pojedyncze gałęzie) oraz sprawdzanie dokumentacji bibliotek i wersji narzędzi |
| [inne narzędzia, jeśli były używane, np. przy przeglądzie literatury lub redakcji sprawozdania] | | |

## W jakim celu i w jakim zakresie

Użycie AI w tym projekcie było **szerokie** i piszemy to wprost.

1. **Kod (C++/CUDA/MPI i Python).** Narzędzie AI napisało większość kodu według naszych wymagań:
   - router i kernel oceny na GPU;
   - algorytm genetyczny i migrację MPI;
   - eksport urządzenia i instancji;
   - baseline SABRE;
   - walidator;
   - skrypty eksperymentów i wykresów;
   - testy.

   Każda zmiana powstawała na osobnej gałęzi i trafiała do `main` dopiero wtedy, gdy uruchomione przez nas testy
   przeszły. Historia gita (131 commitów od 2026-11-03) pokazuje kolejne kroki.
2. **Optymalizacje V1 i V2.** Propozycje zmian wynikały z analizy profili Nsight Systems / Nsight Compute.
   Zmiany wdrażaliśmy dopiero po naszym pomiarze i akceptacji:
   - zrównoleglenie operatorów w OpenMP z osobnym RNG dla każdego potomka;
   - kernel w pamięci współdzielonej.
3. **Dokumentacja techniczna** (katalog `docs/`, ADR, dziennik decyzji). Narzędzie AI przygotowało szkice
   dokumentów, opisy wyników, propozycje podpisów i akapitów. Dokumenty `*-dla-sprawozdania.md` są **materiałem
   źródłowym**, a nie tekstem sprawozdania. Sprawozdanie w LaTeX-u piszemy sami na ich podstawie.
4. **Analiza wyników.** Obejmowała agregację, testy statystyczne (test Fishera), interpretację profili i
   wnioski z prawa Amdahla. AI liczyło je skryptami na zapisanych przez nas wynikach. Liczby w dokumentach pochodzą
   z plików CSV w `results/`, a nie z odpowiedzi modelu.
5. **Sprawdzanie dokumentacji bibliotek** (Qiskit, CUDA, MS-MPI, Nsight) i wersji narzędzi.

## Co robiliśmy sami

- Wybór tematu, zakres projektu i jego uzgodnienie z prowadzącym. Przegląd literatury (milestone 2):
  [uzupełnić, w jakim stopniu bez AI].
- Decyzje projektowe na każdym etapie, m.in.:
  - urządzenie, instancje, definicja TTT i progi;
  - wybór optymalizacji do wdrożenia;
  - schemat migracji;
  - zakończenie optymalizacji.

  AI przedstawiało warianty z argumentami, a decyzję podejmowaliśmy my. Zapis: `docs/dziennik-decyzji.md` i
  `docs/adr/`.
- Przygotowanie środowiska na trzech komputerach (CUDA, MS-MPI, sieć, zapora).
- **Wszystkie uruchomienia:** budowanie, testy (pytest, ctest), testy dymne MPI, profilowanie, kampanie TTT
  (V0, V1, V2, badanie migracji), walidację. AI nie uruchamiało eksperymentów; podawało komendy, a wyniki
  wklejaliśmy do analizy.
- Przegląd i akceptacja każdej zmiany przed scaleniem do `main`.
- Sprawozdanie (LaTeX): [Paulina, ...], [opis].
- [podział pracy w zespole]

## Weryfikacja

Wyników AI nie przyjmowaliśmy na słowo. Poprawność sprawdzały mechanizmy niezależne od generowanego kodu:

- **Walidator w Pythonie/Qiskit, niezależny od routera w C++.** Sprawdza każdy wynik (GA i SABRE) przez CheckMap,
  test strukturalny i globalny wektor stanu 27 kubitów (fidelity ≥ 1−1e-8). Wszystkie przebiegi kampanii przeszły
  walidację (V0, V1 i V2: po 160/160).
- **Testy jednostkowe** (61 w pytest, 4 zestawy w ctest), w tym:
  - GPU = CPU dla 10 000 losowych permutacji na każdej instancji;
  - niezależność wyniku od liczby wątków.
- **Każda optymalizacja zmierzona przed i po** (Nsight Systems, Nsight Compute, kampania TTT). Sprawdzaliśmy też,
  czy nie zmienia wyników algorytmu (identyczne przystosowanie przed i po zmianie V2).
- **Liczby w dokumentach** pochodzą ze skryptów `qmap.experiments` uruchamianych na zapisanych wynikach. Można je
  odtworzyć komendami podanymi w dokumentach.

Rozumiemy przedstawiony kod, optymalizacje i wyniki i jesteśmy gotowi je objaśnić. Odpowiedzialność za materiały
(w tym za ewentualne błędy) ponosimy my.

## Dane

Do narzędzia AI nie przekazywaliśmy danych osobowych ani poufnych. Przetwarzane były kod projektu, publiczne
opisy urządzenia i obwodów oraz nasze wyniki pomiarów.

[Data, podpisy autorów]
