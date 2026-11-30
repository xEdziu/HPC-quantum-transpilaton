# Badanie migracji na V1 – materiał do sprawozdania

Badanie dodatkowe do sekcji 5 (konfiguracja rozproszona): czy inny schemat interwału migracji albo inna topologia
zmienia TTT w konfiguracji 3-hostowej. Plan: [kampania-iteracja-1.md](kampania-iteracja-1.md), punkt 10. Wyniki
kampanii V1, z której pochodzi wariant bazowy: [wyniki-v1-dla-sprawozdania.md](wyniki-v1-dla-sprawozdania.md).

## Najważniejsze w trzech zdaniach

1. Żaden z trzech alternatywnych wariantów migracji nie jest lepszy od używanego w kampaniach `adaptiveB` z
   topologią „wszyscy do wszystkich”. Na trzech z czterech instancji różnice mieszczą się w rozrzucie.
2. Wyraźna różnica wystąpiła tylko na qaoa_n24 przy ostrych progach: wariant bazowy osiąga ε = 5 % w 8/10
   przebiegów, a `adaptiveA` w 2/10 (test Fishera p ≈ 0,02), pierścień w 4/10, stały interwał w 6/10.
3. Wybór migracji ma mniejszy wpływ na TTT niż zmiana wydajności (V0 → V1), ale na trudniejszej instancji może
   zdecydować o tym, czy próg w ogóle zostanie osiągnięty.

## Protokół

| Parametr | Wartość |
|---|---|
| Wersja | V1 (bez zmian w kodzie), sesja nocna 2026-11-29/30 |
| Konfiguracja | `rtx5080+rtx5070+rtx3060`, populacje 262 144 / 65 536 / 131 072 |
| Instancje, progi, limit | qft_n12, qft_n20, qaoa_n16, qaoa_n24; progi z pilotażu V0; 120 s |
| Powtórzenia | 10 na wariant i instancję, ziarna 1–10; warianty przeplecione przebieg po przebiegu |
| Wariant bazowy | `adaptiveB` / `all` z kampanii V1 (`results/runs-v1`, sesja 2026-11-25/26) |
| Poprawność | 120/120 przebiegów `valid` (CheckMap, test strukturalny, globalny wektor stanu), pusty `failed_runs.log` |

Warianty (definicje: Mambrini i Sudholt 2015; implementacja `cpp/src/migration.cpp`; oba schematy adaptacyjne
startują od τ = 1 generacji):

| Wariant | Kiedy wyspa wysyła najlepszego osobnika | Do kogo |
|---|---|---|
| `adaptiveB` / `all` (bazowy) | na końcu okresu τ generacji; potem τ := ⌈τ/2⌉, jeśli w okresie była poprawa, inaczej τ := 2τ | do obu pozostałych wysp |
| `fixed:100` / `all` | co 100 generacji | do obu pozostałych wysp |
| `adaptiveA` / `all` | natychmiast po każdej poprawie (τ := 1); po τ generacjach bez poprawy migracja i τ := 2τ | do obu pozostałych wysp |
| `adaptiveB` / `ring` | jak bazowy | tylko do następnej wyspy w pierścieniu 0 → 1 → 2 → 0 |

## Tabela M1 – odsetek sukcesów i mediana TTT [s]

| Instancja | ε | Próg | adaptiveB / all (bazowy) | fixed:100 / all | adaptiveA / all | adaptiveB / ring |
|---|---|---:|---:|---:|---:|---:|
| qft_n12 | 0,10 | 165 | 10/10, 0,12 | 10/10, 0,16 | 10/10, 0,12 | 10/10, 0,11 |
| qft_n12 | 0,05 | 158 | 10/10, 0,59 | 10/10, 0,63 | 10/10, 0,65 | 10/10, 0,56 |
| qft_n12 | 0,02 | 153 | 9/10, 3,17 | 9/10, 2,58 | 10/10, 1,92 | 9/10, 2,43 |
| qft_n20 | 0,10 | 720 | 10/10, 0,68 | 10/10, 1,20 | 10/10, 0,70 | 10/10, 1,33 |
| qft_n20 | 0,05 | 687 | 8/10, 9,52 | 6/10, 71,7 | 9/10, 8,39 | 8/10, 14,5 |
| qft_n20 | 0,02 | 668 | 0/10, > 120 (cenz.) | 1/10, > 120 (cenz.) | 2/10, > 120 (cenz.) | 0/10, > 120 (cenz.) |
| qaoa_n16 | 0,10 | 30 | 9/10, 1,17 | 10/10, 1,78 | 9/10, 1,08 | 8/10, 2,02 |
| qaoa_n16 | 0,05 | 29 | 9/10, 1,52 | 9/10, 2,11 | 9/10, 2,09 | 8/10, 2,02 |
| qaoa_n16 | 0,02 | 28 | 7/10, 3,19 | 7/10, 2,71 | 8/10, 2,75 | 8/10, 3,70 |
| qaoa_n24 | 0,10 | 57 | 9/10, 2,60 | 9/10, 2,31 | 8/10, 3,81 | 9/10, 5,39 |
| qaoa_n24 | 0,05 | 54 | 8/10, 3,94 | 6/10, 5,05 | 2/10, > 120 (cenz.) | 4/10, > 120 (cenz.) |
| qaoa_n24 | 0,02 | 53 | 7/10, 4,32 | 5/10, 68,3 | 2/10, > 120 (cenz.) | 3/10, > 120 (cenz.) |

„> 120 (cenz.)” oznacza, że próg osiągnęło mniej niż 5 z 10 przebiegów, więc mediana leży powyżej limitu czasu.

Jak czytać:

- **qft_n12 i qaoa_n16** (krótkie obwody, progi osiągane w 1–4 s): wszystkie warianty dają 7–10/10 sukcesów i
  mediany w tym samym rzędzie wielkości. Różnice median (np. 3,2 vs 1,9 s) przy n = 10 nie są istotne.
- **qft_n20**: ε = 10 % wszystkie 10/10. Przy ε = 5 % stały interwał ma medianę 71,7 s wobec 9,5 s (6/10 vs 8/10
  sukcesów; różnica odsetka nieistotna, p ≈ 0,63). Przy ε = 2 % wszystkie warianty prawie zawodzą (0–2/10) –
  ograniczenie algorytmu, nie migracji.
- **qaoa_n24** to jedyna instancja z wyraźną różnicą. Przy ε = 5 % i 2 % wariant bazowy osiąga próg w 8/10 i 7/10
  przebiegów, `fixed:100` w 6/10 i 5/10, pierścień w 4/10 i 3/10, a `adaptiveA` w 2/10 i 2/10. Istotna statystycznie
  (Fisher, dwustronny) jest tylko różnica bazowy – `adaptiveA` przy ε = 5 % (p ≈ 0,023); przy ε = 2 % p ≈ 0,07,
  dla pierścienia p ≈ 0,17.

Interpretacja (hipoteza, niezweryfikowana osobnym eksperymentem): na qaoa_n24 wyspy, które przestają skutecznie
dzielić się rozwiązaniami, utykają w różnych lokalnych minimach. W nieudanych przebiegach `adaptiveA` i pierścienia
liczba migrantów na sekundę spada do 0,7–2,6, a w wariancie bazowym wynosi ok. 25 (`migrants_sent` w logach
ranków; mediana po przebiegach). Ta liczba zależy jednak od samego wyniku: przebieg zakończony sukcesem trwa krótko,
a w długim przebiegu bez poprawy interwał adaptacyjny rośnie wykładniczo. Nie da się więc z niej wyprowadzić
związku przyczynowego.

## Jakość i przepustowość

Najlepsza liczba SWAP (minimum z 10 przebiegów wariantu):

| Instancja | bazowy | fixed100-all | adaptiveA-all | adaptiveB-ring |
|---|---:|---:|---:|---:|
| qft_n12 | 150 | 150 | 152 | 151 |
| qft_n20 | 670 | 667 | 668 | 672 |
| qaoa_n16 | 27 | 28 | 28 | 26 |
| qaoa_n24 | 52 | 53 | 52 | 53 |

Różnice 1–3 SWAP mieszczą się w rozrzucie między przebiegami. Pierścień znalazł dla qaoa_n16 rozwiązanie z 26
SWAP – tak samo dobre jak najlepsze z kampanii V0.

Przepustowość wszystkich trzech wariantów jest o 1–6 % niższa niż w wariancie bazowym, także w pierścieniu, który
wysyła mniej wiadomości. Wynika to raczej z innej sesji pomiarowej niż z kosztu migracji (migrant to 31 bajtów).
Różnica tego rzędu nie tłumaczy różnic w TTT z tabeli M1.

## Wykresy

`results/plots-migration/compare_adaptiveB-all_<wariant>_eps{0.10,0.05,0.02}.png` – ten sam format co porównanie
V0/V1: dla każdej instancji mediana TTT obu wariantów i odsetek sukcesów. Do sprawozdania wystarczy jeden wykres:
`compare_adaptiveB-all_adaptiveA-all_eps0.05.png`.

**Proponowany podpis:** „Wpływ schematu interwału migracji na TTT w konfiguracji 3-hostowej (V1, ε = 5 %,
10 przebiegów). Schemat A (migracja po każdej poprawie) jest gorszy od schematu B na qaoa_n24 (2/10 vs 8/10
sukcesów); na pozostałych instancjach różnice mieszczą się w rozrzucie.”

Liczby: `results/plots-migration/compare_adaptiveB-all_<wariant>.csv`.

## Wniosek do sekcji 5 (gotowy akapit do przeredagowania)

> Dodatkowo zbadano wpływ strategii migracji na TTT w konfiguracji trzech komputerów (wersja V1, 4 instancje,
> 10 przebiegów na wariant, 120 przebiegów poprawnych w walidacji). Porównano używany w kampaniach adaptacyjny
> schemat B z topologią „wszyscy do wszystkich” ze stałym interwałem 100 generacji, adaptacyjnym schematem A oraz
> topologią pierścienia. Na trzech z czterech instancji różnice odsetka sukcesów i mediany TTT mieściły się w
> rozrzucie między przebiegami. Na qaoa_n24 przy ostrych progach schemat B okazał się wyraźnie lepszy: próg
> ε = 5 % osiągnięto w 8 z 10 przebiegów, wobec 6/10 dla stałego interwału, 4/10 dla pierścienia i 2/10 dla
> schematu A (p ≈ 0,02). Potwierdza to wybór schematu B jako domyślnego. Wpływ strategii migracji na TTT jest
> mniejszy niż wpływ wydajności implementacji, ale na trudniejszych instancjach może decydować o osiągnięciu
> progu.

## Zagrożenia trafności

- **Wariant bazowy z innej sesji** (2026-11-25/26). Pozostałe trzy warianty mierzono razem, przeplecione. Różnica
  przepustowości 1–6 % wskazuje, że warunki sesji nie były identyczne.
- **n = 10.** Istotna statystycznie jest jedna różnica (qaoa_n24, ε = 5 %, bazowy vs `adaptiveA`). Przy 12
  porównaniach na wariant jeden wynik z p ≈ 0,02 może być przypadkowy; to wynik do potwierdzenia, nie pewnik.
- **Jedna konfiguracja i jeden zestaw populacji.** Wyniki dotyczą 3 wysp o różnej szybkości; przy innej liczbie
  wysp lub populacjach ranking wariantów może być inny.
- **Interwał w generacjach, nie w czasie.** Szybka wyspa (laptop, mała populacja) migruje częściej w czasie
  rzeczywistym niż wolniejsze (ADR 0008).

## Pliki

| Plik | Zawartość |
|---|---|
| `results/plots-migration/compare_adaptiveB-all_<wariant>.csv` | bazowy i wariant obok siebie, każda komórka instancja × ε |
| `results/plots-migration/compare_adaptiveB-all_<wariant>_eps*.png` | wykresy porównania |
| `results/runs-v1-migration/<wariant>/...` | surowe przebiegi (`summary.json`, logi ranków, `validate.json`); poza archiwum |
