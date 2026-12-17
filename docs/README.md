# Dokumentacja projektu Miara

Miara to aplikacja mobilna osobistego dietetyka AI. Ten katalog jest punktem wejścia do pracy projektowej, implementacji i odbioru MVP. **Źródłem zakresu** są [wymagania zaliczeniowe i opis MVP](wymagania.md) oraz [wymagania funkcjonalne i przypadki użycia](wymagania_funkcjonalne_i_przypadki_uzycia.md). Identyfikatory `RF-M01`–`RF-M22` odnoszą się do MVP; `RF-R01`–`RF-R05` opisują rozwój po MVP.

## Stan na 29 listopada 2026

- Istnieją klient Flutter z zakładkami, wyszukiwaniem i logowaniem do API oraz backend FastAPI z PostgreSQL, migracją startową i częścią operacji domenowych. Profil, plan i dziennik klienta nadal wymagają zastąpienia demonstracyjnego stanu rzeczywistymi danymi.
- Repozytorium zawiera Compose, Dockerfile, workflow CI oraz testy klienta, kontraktu, readiness i części API. Ich obecność nie jest dowodem zakończenia funkcji lub odbioru nowych ustaleń.
- Środowisko właściciela to emulator Androida i lokalne FastAPI/PostgreSQL, przy skali do 10 użytkowników. Fizyczny telefon nie został wskazany (ADR-026).
- ADR-016–026 utrwalają decyzje o Firebase z zachowaniem kont, sesji i synchronizacji, lokalnym OCR, danych żywieniowych, rachunku, historii celów oraz retencji. Dokumenty są **opisem docelowego zachowania**; implementacja, migracje i dowody nadal wymagają odpowiednich zadań.
- [Backlog wykonawczy](backlog-mvp.md) zawiera **34 zadania T-01–T-34**, zależności, priorytety i kryteria odbioru. Zachowano wcześniejsze ID T-01–T-26; nie utworzono drugiej kolejki tych samych prac.
- Właściciel potwierdził lokalny dostęp do backendu 30 listopada 2026. Przy zajętym modelu aplikacja pokazuje oczekiwanie w krótkiej kolejce. Termin demonstracji pozostaje do ustalenia.
- [Model danych](model-danych.md), [opis API](kontrakt-api.md), [OpenAPI](api/openapi.json) i rzeczywista implementacja wymagają uzgodnienia w T-05. Walidacja dokumentu OpenAPI nie zastępuje testu klient–serwer.

## Mapa dokumentacji

| Potrzeba | Dokument |
| --- | --- |
| Uruchomienie FastAPI/PostgreSQL w Dockerze i procesy CI | [Kontenery i CI](kontenery-i-ci.md) |
| Cel produktu, granice MVP, miary odbioru | [Karta projektu](karta-projektu.md) |
| Funkcje i przypadki użycia | [Wymagania funkcjonalne](wymagania_funkcjonalne_i_przypadki_uzycia.md) |
| Jakość, bezpieczeństwo, wydajność, dostępność | [Wymagania niefunkcjonalne](wymagania-niefunkcjonalne.md) |
| Moduły i przepływy danych | [Architektura](architektura.md) |
| Encje, relacje i reguły trwałości | [Model danych](model-danych.md) |
| Granica aplikacja–serwer | [Kontrakt API](kontrakt-api.md) |
| Maszynowy kontrakt, przykłady i walidacja | [OpenAPI v0.1.0](api/README.md) |
| Przyjęte odpowiedzi o API, sesji, offline, konfliktach i stanach widoków | [Ustalenia API i stanów klienta](ustalenia-api-i-stany.md) |
| Strony z przepisami, baza żywieniowa, model AI, OCR | [Integracje zewnętrzne](integracje-zewnetrzne.md) |
| Wybory techniczne, założenia i kwestie otwarte | [Decyzje projektowe](decyzje-projektowe.md) |
| Kolejność prac, bramki i Definition of Done | [Plan wytwarzania](plan-wytwarzania.md) |
| Zadania po ustaleniach: 34 karty z zależnościami i odbiorem | [Backlog wykonawczy MVP](backlog-mvp.md) |
| Powtarzalne karty pracy | [Szablony zadań](szablony-zadan.md) |
| Wymaganie → zadanie → dowód | [Macierz śladowania](macierz-sladowania.md) |
| Testowanie logiki i widoków | [Plan testów jednostkowych](plan-testow-jednostkowych.md) |
| Testowanie współpracy modułów i przepływów | [Plan testów integracyjnych](plan-testow-integracyjnych.md) |
| Listy do odhaczenia podczas pracy i odbioru | [Checklisty](checklisty.md) |

## Jak z tego korzystać

1. Sprawdź przyjęte decyzje i otwarte zależności w [backlogu](backlog-mvp.md) oraz [rejestrze decyzji](decyzje-projektowe.md). Zamknięte wybory produktowe są podstawą pracy; kwestie nieodpowiedziane pozostają otwarte.
2. Bierz zadania w kolejności zależności; start obejmuje T-01, T-02 i T-03. Korzystaj z gotowych kart lub [szablonu](szablony-zadan.md), wpisując właściciela i dowód odbioru.
3. W PR pokaż powiązanie z `RF-Mxx`, testy, wynik checklisty i zmianę dokumentacji, jeśli kontrakt lub zachowanie się zmieniło.
4. Przy odbiorze MVP przejdź [macierz śladowania](macierz-sladowania.md) i [checklistę odbioru](checklisty.md). Sam status „zrobione” w backlogu nie zastępuje demonstracji funkcji.

## Zasada aktualizacji

Zmiana zachowania produktu aktualizuje wymaganie, kontrakt, test i zadanie w tym samym PR. Decyzje techniczne zapisujemy przed wdrożeniem rozwiązania, a wynik weryfikacji po wdrożeniu. Dane i wartości w prototypie pozostają demonstracyjne, dopóki nie zastąpią ich implementacje potwierdzone testami.
