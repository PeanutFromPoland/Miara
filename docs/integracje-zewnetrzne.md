# Integracje zewnętrzne i ich granice

> Plan integracyjny MVP i wyniki prób poszczególnych adapterów. Wymagania źródłowe: [RF-M01–RF-M21](wymagania_funkcjonalne_i_przypadki_uzycia.md). AniaGotuje.pl wybrano jako podstawowe źródło przepisów w ADR-012 (13 listopada 2026); wcześniejszy przegląd kandydatów opisuje ADR-011. Dopuszczalność retencji treści i pobierania mediów nie została potwierdzona.

## Zasada wspólna

Własny serwer wywołuje sieciowe źródła przepisów, danych żywieniowych i modelu przez adaptery; aplikacja mobilna korzysta z adapterów systemowych aparatu i ewentualnie OCR. Adapter zwraca dane z identyfikatorem źródła, datą, jednostkami i statusem jakości albo jawny błąd. Logika domenowa nie zależy od formatu odpowiedzi konkretnego dostawcy. Atrapy i zestawy utrwalonych odpowiedzi umożliwiają testy bez sieci. Klucze i limity usług serwerowych pozostają po stronie serwera; klient mobilny otrzymuje tylko dane potrzebne do widoku.

| Integracja | Wejście | Wyjście i pochodzenie | Typowe awarie | Reakcja |
| --- | --- | --- | --- | --- |
| Publiczne przepisy i wyszukiwanie | Kryteria dania | URL, tytuł, data odczytu i dozwolone metadane; pola analityczne tylko przy potwierdzonej podstawie | Blokada, zmiana HTML, brak pól, duplikat | Pominąć niedozwolone źródło, oznaczyć luki, nie tworzyć fikcyjnego przepisu |
| Zewnętrzna baza żywieniowa/API | Nazwa i wariant produktu | ID produktu, jednostka odniesienia, kcal i makro, data/źródło | Limit, brak produktu, niejednoznaczny wariant, brak makro | Kandydaci do wyboru lub brak danych; częściowy szacunek |
| OpenAI API lub LM Studio | Zadanie ekstrakcji/dopasowania wraz z dozwolonym kontekstem | Ustrukturyzowana propozycja i uzasadnienie | Timeout, niepoprawny JSON, treść wymyślona, brak serwera | Walidacja schematu i źródła; błąd bez samoczynnej zmiany dostawcy |
| Firebase Authentication (hasło lub Google) | Poświadczenie logowania; zweryfikowany token przekazywany do własnego API | Zweryfikowana tożsamość powiązana z istniejącym kontem | Odmowa użytkownika, nieważny token, brak sieci, niepotwierdzony email nowego konta hasłowego | Czytelny błąd; brak dostępu do danych bez spełnienia zasad ADR-016–018; kontrakt tokenów z API do doprecyzowania |
| Aparat, galeria i lokalne OCR | Zdjęcie etykiety z aparatu albo telefonu | Szkic wartości i jednostki, offline od pierwszego użycia | Odmowa dostępu, rozmycie, błędny odczyt | Ręczny wpis lub korekta; po zatwierdzeniu zachowanie danych bez zdjęcia, oryginał galerii nienaruszony (ADR-019) |

## Publiczne przepisy

RF-M05 wymaga publicznie dostępnych stron, bez płatnego planu API z przepisami. W ramach T-02 sprawdzono reprezentatywne strony z `centrumrespo.pl`, `przepisy.pl`, `kwestiasmaku.com` oraz `zdrowe-odzywianie-przepisy.blogspot.com`. Publiczne HTML jest technicznie parsowalne: przykłady zawierają tytuł, składniki z ilościami, porcje, instrukcje, czas, a niekiedy wartości żywieniowe. Serwisy mogą pokazywać obrazy; to nie daje samo w sobie prawa do ich kopiowania. Szczegóły próby i decyzji są w [ADR-011](decyzje-projektowe.md).

**Źródło podstawowe:** [AniaGotuje.pl](https://aniagotuje.pl/), wybrane przez właściciela projektu 13 listopada 2026 w [ADR-012](decyzje-projektowe.md#adr-012--aniagotujepl-jako-podstawowe-źródło-przepisów). Pierwszy adapter i próbki ekstrakcji dotyczą `aniagotuje.pl`. Zakres obejmuje dostępne składniki i ilości, instrukcje, czasy przygotowania i obróbki, porcje lub masę dania oraz deklarowane wartości odżywcze. Podstawę wartości (np. 100 g) zachowywać jawnie; nie zamieniać masy całego dania na liczbę porcji. Dane żywieniowe portalu są danymi źródłowymi i nie zastępują osobnej bazy do obliczeń z RF-M10–M12. Cztery domeny z ADR-011 pozostają kandydatami uzupełniającymi.

**Eksperyment techniczny:** obejmuje źródło podstawowe i kandydatów z ADR-011, tylko dla stron publicznych, które nie wymagają logowania ani obchodzenia zabezpieczeń. Dla każdego żądania sprawdzać aktualny `robots.txt`, warunki serwisu, ograniczenia techniczne i rozsądny limit częstotliwości. Natychmiast respektować odmowę, blokadę, `noindex`/inne sygnały i żądanie właściciela; nie obchodzić CAPTCHA, paywalla ani limitów. Przed produkcyjnym uruchomieniem ponownie zweryfikować dopuszczalność dla konkretnego celu i sposobu użycia.

**Przechowywanie i prezentacja:** bez indywidualnej licencji/zgody utrwalać wyłącznie kanoniczny URL, domenę, tytuł, datę odczytu i minimalne metadane potrzebne do deduplikacji/odtworzenia linku. Nie pobierać, hostować ani redystrybuować zdjęć; wyświetlać obraz tylko przez link do strony źródłowej albo po uzyskaniu zgody. Nie zachowywać pełnego tekstu przepisu ani instrukcji jako trwałej kopii. Pól składników i ilości używanych do wyliczeń nie wolno automatycznie traktować jako wolnych od ograniczeń: przed ich trwałym zapisem należy udokumentować licencję/zgodę albo potwierdzoną podstawę prawną i zakres dozwolonego użycia; w przeciwnym razie ograniczyć użycie do dozwolonego przetwarzania tymczasowego (jeżeli potwierdzone) lub pominąć źródło. Zawsze zachowywać źródło i link.

Adapter rozdziela odkrywanie adresu, pobranie strony i ekstrakcję pól. Preferuje jawne dane strukturalne, jeśli są dostępne i dozwolone. Ekstrakcję modelową uruchamia tylko dla niejednoznacznych pól; wynik modelu przechodzi walidację. Kanoniczny URL i odcisk techniczny odpowiedzi mogą służyć deduplikacji, ale nie mogą stać się pretekstem do archiwizacji treści objętej prawami. Każda propozycja zmian składników tworzy własną wersję z pochodzeniem i listą zmian (RF-M08–M09).

### Weryfikacja AniaGotuje z 30 listopada 2026 (T-02)

- Publiczny `robots.txt` deklaruje dostęp i wskazuje sitemapę. Stopka serwisu zastrzega kopiowanie tekstów i zdjęć. W sprawdzonych materiałach brak publicznej zgody na automatyczne pobieranie i trwałą retencję składników, instrukcji, danych żywieniowych lub zdjęć. Wydawca udostępnia kontakt do uzgodnienia warunków. [Robots.txt](https://aniagotuje.pl/robots.txt), [zastrzeżenie w stopce serwisu](https://aniagotuje.pl/szukaj), [kontakt](https://aniagotuje.pl/info/wspolpraca).
- Publiczny odczyt dwóch przykładowych stron potwierdził obecność tytułu, składników, instrukcji i informacji o wartości odżywczej na 100 g. Oznaczenie porcji lub masy może wymagać rozpoznania jednostki. Materiałów ze stron nie umieszczono w testach ani w repozytorium. [Jajecznica](https://aniagotuje.pl/przepis/jajecznica), [placki z kaszy jaglanej](https://aniagotuje.pl/przepis/placki-z-kaszy-jaglanej).
- Do czasu potwierdzenia warunków oba warianty adaptera pozostają domyślnie wyłączone. W trybie metadanych przewidziano tytuł, kanoniczny URL, domenę i datę. Rejestrowanie treści oraz przekazanie jej do modelu wymaga dodatkowo udokumentowanej podstawy dla konkretnego źródła i ustawienia `SOURCE_CONTENT_PROCESSING_ALLOWED`. Przy odmowie lub HTTP 429 adapter przerywa bieżące pobieranie. Wbudowany limit wynosi dwa żądania na sekundę w jednym procesie. Wydawca nie potwierdził tego limitu.
- Testy używają niezależnych, syntetycznych stron kompletnej i niepełnej oraz odpowiedzi z zakazem odczytu i indeksowania. Sprawdzają też blokadę przekazania treści bez obu warunków. Wdrożenie wyszukiwania rzeczywistych przepisów T-14 czeka na potwierdzenie dopuszczalnego użycia.

## Dane żywieniowe

Wyboru API należy dokonać po próbie na rzeczywistych polskich składnikach i produktach. Kryteria: licencja, limit, koszt, dostępność, pokrycie, jednostki, szczegółowość makro, wersjonowanie i możliwość przechowywania migawek. Lista próbna powinna obejmować produkty surowe i gotowe, różne odmiany, niejednoznaczne nazwy oraz braki wartości. Wynik próby i decyzja trafiają do [rejestru decyzji](decyzje-projektowe.md).

ADR-021 ustala budżet danych żywieniowych na 0 zł miesięcznie: oceniamy wyłącznie bezpłatne źródła. Pierwszeństwo przy wyborze ma pokrycie polskich produktów opakowanych konkretnych marek, z zachowaniem potrzeby obsługi składników przepisów. Wybrano Open Food Facts dla rozpoznanych produktów markowych i USDA FoodData Central SR Legacy dla jednoznacznie określonych podstawowych składników. Jednoznaczne dopasowanie może być użyte automatycznie; przy wątpliwej tożsamości lub odmianie produktu wymagamy potwierdzenia użytkownika przed włączeniem wartości do rachunku. Samo podobieństwo nazwy lub pojedynczy wynik nie wystarczają do uznania dopasowania za jednoznaczne.

Zewnętrzna wartość ma obowiązkowe: identyfikator produktu, źródło, datę, podstawę (`per_amount`, `per_unit`) i status dopasowania. Przelicznik sztuk, łyżek i szklanek do g/ml wymaga osobnej podstawy. Obliczenia wykonuje własny moduł deterministyczny; model AI nie jest źródłem kcal. Czas cache musi wynikać z licencji i oczekiwanej aktualności danych. Przy braku API serwer nie podaje pełnego szacunku (RF-M10–M12, RF-M15).

ADR-023 wymaga zweryfikowanego przelicznika dla konkretnego składnika i warunków miary, z identyfikowalnym źródłem oraz wersją. Bez niego użytkownik uzupełnia ilość w g/ml. Dane surowego i gotowego produktu pozostają rozdzielone; MVP nie stosuje korekt strat obróbki. Masa całego gotowego dania może służyć do rozdzielenia sumy użytych składników na zjedzoną masę, ale nie jest wyprowadzana automatycznie z mas surowych składników.

ADR-022 określa zachowanie przy braku dokładnego produktu konkretnej marki: użytkownik uzupełnia dane jego etykietą przez OCR lub ręcznie, bez podmieniania wartości na dane podobnego produktu lub innej marki. Do czasu zatwierdzenia pozostają jawne braki.

### Wynik próby dostawców z 30 listopada 2026 (T-03)

| Źródło | Wynik i zakres MVP |
| --- | --- |
| Open Food Facts | Wybrano do produktów markowych. Odczyt bez opłat, identyfikator GTIN, odrębny wariant produktu i jawna podstawa 100 g albo 100 ml. Wspólny limit backendu wynosi 15 odczytów produktów na minutę i 10 wyszukiwań na minutę. Serwer identyfikuje aplikację w nagłówku User-Agent. Dane źródłowe są przypisywane dostawcy i przechowywane oddzielnie z zachowaniem ODbL, w tym zasad przypisania i udostępniania bazy pochodnej. |
| USDA FoodData Central | Wybrano zbiór SR Legacy do podstawowych składników o dokładnie określonym stanie i wariancie. Powtarzalna próba pochodzi z publicznego wydania 2018-04. Wartości dla wybranych składników są na 100 g. Dane są dostępne na zasadach CC0. API wymaga własnego klucza i ma standardowy limit 1000 żądań na godzinę. Import wersjonowanego wydania pozwala pracować lokalnie bez zależności od klucza API. |

[Dokumentacja API Open Food Facts](https://openfoodfacts.github.io/documentation/docs/Product-Opener/api/), [zasady ODbL](https://support.openfoodfacts.org/help/en-gb/12-api-data-reuse/94-are-there-conditions-to-use-the-api), [zbiory USDA](https://fdc.nal.usda.gov/download-datasets/), [API i zasady wykorzystania USDA](https://fdc.nal.usda.gov/api-guide/).

Odczytano poniższe rekordy testowe po GTIN przez Open Food Facts v2. Wartości są wynikiem odczytu bazy i wymagają zgodności z rzeczywistą etykietą przy użyciu. Starsze API v2 opisuje próbę, a wersję i mapowanie pól adaptera należy zatwierdzić po testach T-12.

| GTIN | Rekord i wariant | Podstawa | kcal | B / W / T w g |
| --- | --- | --- | --- | --- |
| 5901588400280 | Wedel Ptasie Mleczko waniliowe | 100 g | 446,81 | 2,8 / 57 / 22 |
| 5901588400297 | Wedel Ptasie Mleczko śmietankowe | 100 g | 449 | 3,5 / 58 / 22 |
| 5901588400310 | Wedel Ptasie Mleczko czekoladowe | 100 g | 443 | 3 / 56 / 22 |
| 5901588400303 | Wedel Ptasie Mleczko cytrynowe | 100 g | 441 | 2,8 / 57 / 22 |
| 5900512320359 | Mlekovita Mleko Wypasione 3,2% | 100 ml | 60 | 3,2 / 4,7 / 3,2 |
| 5900531000010 | Piątnica Serek Wiejski klasyczny | 100 g | 48,5 | 11 / 2 / 5 |
| 5900531007019 | Piątnica Serek Wiejski wysokobiałkowy | 100 g | 92,5 | 14 / 2,4 / 3 |
| 5900531004308 | Piątnica Serek Wiejski bez laktozy | 100 g | 97 | 11 / 2 / 5 |
| 5900334000859 | Tymbark Jabłko Mięta 0,25 l | 100 g podane przez API | 36 | 0 / 9 / 0 |
| 5908230521485 | Tarczyński Kabanosy wieprzowe | 100 g | 507 | 26 / 5,2 / 42 |

Warianty Wedla i Piątnicy pozostają oddzielne. Rekord klasycznego serka wymaga kontroli energii względem makro, a napój wymaga sprawdzenia podstawy z etykiety. Wyszukanie nieistniejącej marki nie wskazało produktu. Dodatkowy rekord Mlekovity `5900512300320` miał nazwę „.” mimo liczbowych makr. Kontrolny GTIN `0000000000000` zwrócił brak rekordu i wszystkich danych. Przy braku identyfikowalnego wariantu, poprawnej podstawy lub wiarygodnej etykiety aplikacja kieruje do OCR albo ręcznego wpisu. Znane zera są zachowywane.

| FDC ID | Składnik w SR Legacy i jego stan | kcal / 100 g | B / W / T w g na 100 g |
| --- | --- | --- | --- |
| 170393 | Marchew surowa | 41 | 0,93 / 9,58 / 0,24 |
| 169756 | Ryż biały długoziarnisty surowy, niewzbogacany | 365 | 7,13 / 79,95 / 0,66 |
| 171287 | Jajo całe surowe | 143 | 12,56 / 0,72 / 9,51 |
| 173904 | Płatki owsiane suche, niewzbogacane | 379 | 13,15 / 67,7 / 6,52 |
| 168202 | Jabłko Golden Delicious ze skórką, surowe | 57 | 0,28 / 13,6 / 0,15 |

## Dostawca modelu AI

Wybór **OpenAI API albo LM Studio** jest wymaganiem RF-M21 i następuje podczas inicjalizacji serwera przez operatora. Konfiguracja zawiera typ dostawcy, adres usługi, identyfikator modelu, poświadczenie jeśli wymagane, timeout i limit wywołań. Serwer waliduje kompletność i podstawową łączność konfiguracji. Błąd inicjalizacji jest jawny; serwer nie przełącza dostawcy samoczynnie. Operacje zależne od modelu zwracają błąd, gdy wybrany dostawca jest później niedostępny.

Adapter przyjmuje zadanie domenowe i zwraca wersjonowany schemat, niezależny od dostawcy. Odpowiedź modelu jest niezaufana: należy sprawdzić typy, zakresy, obecność źródeł i zgodność z materiałem wejściowym. Wyszukana strona nie może przez swoją treść zmienić instrukcji systemu ani skłonić serwera do ujawnienia sekretów. Do modelu trafia minimalny fragment przepisu; dane profilu są ograniczane do pól potrzebnych do zadania. Trzeba ustalić, które dane mogą opuszczać serwer przy wyborze OpenAI API, i opisać to użytkownikowi.

## Google, aparat i OCR

Docelowe logowanie hasłem i przez Google korzysta z Firebase Authentication. Serwer weryfikuje poświadczenie po stronie zaufanej i wiąże zweryfikowaną tożsamość z jednym kontem; sam identyfikator przesłany przez klienta nie wystarcza. ADR-016–017 wymagają zachowania istniejących kont i ich danych, dopuszczają jednorazowe ustawienie nowego hasła przez link email przy migracji, wymagają weryfikacji email nowego konta hasłowego oraz potwierdzenia dostępu do istniejącego konta przed połączeniem metod. Szczegółowy kontrakt tokenów z własnym API pozostaje otwarty.

Aparat telefonu spełnia wymóg użycia sensora. Użytkownik nadaje dostęp dopiero przy rozpoczęciu korzystania z danej funkcji i może też wybrać istniejące zdjęcie z telefonu. Przy odmowie lub nieczytelnym obrazie pozostaje ręczne wprowadzenie danych. Zgodnie z ADR-019 OCR działa na urządzeniu bez sieci od pierwszego skanowania, bez wcześniejszego pobrania modułu. Odczytuje kcal, białko, węglowodany, tłuszcz i jednostkę odniesienia, ale każde pole może pozostać nieznane. Użytkownik poprawia wynik i podaje spożytą ilość przed utworzeniem wpisu w dzienniku. Po zatwierdzeniu zachowujemy dane, bez archiwizacji zdjęcia lub synchronizacji obrazu; kopia aplikacji jest usuwana, a oryginał galerii pozostaje nienaruszony. W ADR-107 pozostaje dobór silnika OCR, jego licencji i próba jakości na polskich etykietach, a w ADR-111 szczegóły cyklu życia tymczasowych szkiców.

## Kontrole operacyjne i testowe

- Dla każdego adaptera: timeout, limit równoległości, kontrolowane ponowienia tylko dla bezpiecznych operacji, metryki błędów i możliwość wyłączenia wadliwego źródła.
- Dla każdej odpowiedzi: data pozyskania, źródło i wersja parsera/adaptera; dane zewnętrzne są walidowane, a niespójności logowane bez danych wrażliwych.
- Testy jednostkowe używają przypadków pustych, częściowych, niejednoznacznych i błędnych. Testy integracyjne używają kontrolowanych odpowiedzi oraz ograniczonego testu z dostawcą po wyborze usługi.
- Środowiska deweloperskie i CI nie wymagają prawdziwych sekretów. Testy z usługą zewnętrzną uruchamia się osobno, z limitami kosztu i oznaczeniem źródła.
- Zmiana warunków lub struktury źródła wymaga ponownego przeglądu adaptera i testów regresji; wynik użytkownika nadal pokazuje źródło i niepewność.

Powiązane dokumenty: [architektura](architektura.md), [model danych](model-danych.md), [kontrakt API](kontrakt-api.md).
