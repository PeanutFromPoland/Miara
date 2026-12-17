# Kontenery i ciągła integracja

## Komponenty i kolejność startu

| Usługa Compose | Rola | Warunek uruchomienia |
| --- | --- | --- |
| `db` | PostgreSQL 17, dane w `postgres_data` | Gotowość sprawdza `pg_isready`. |
| `migrate` | Ten sam obraz co API, polecenie `alembic upgrade head` | Zdrowa baza; po wykonaniu kończy pracę. |
| `server` | Python 3.13, FastAPI/Uvicorn na porcie 8000 | Zdrowa baza i poprawnie zakończona migracja. |

Samo utworzenie kontenera nie oznacza gotowości usługi. `depends_on` z warunkami
zdrowia i zakończenia migracji blokuje start API przy niedostępnej bazie albo
błędnej migracji. Nie stosujemy opóźnień typu `sleep 10`.

API działa jako użytkownik o UID 10001, z systemem plików tylko do odczytu
i zapisywalnym `/tmp`. Obraz zawiera wyłącznie zależności, kod aplikacji,
migracje oraz `alembic.ini`; lokalne `.env`, wirtualne środowiska i kopie
konfliktowe nie wchodzą do kontekstu budowania. Wspólne parametry obrazu
i środowiska dla `migrate` i `server` znajdują się w `x-server` w `compose.yaml`.

Uvicorn uruchamia **jeden proces**. Zadania wyszukiwania zapisują stan w PostgreSQL. Kolejka obsługuje jedno aktywne wyszukiwanie i do trzech oczekujących. Po restarcie proces podejmuje najstarsze niezakończone zadanie z zachowaniem jego identyfikatora i terminu.

## Konfiguracja i sieć

Wymagane są Docker z silnikiem Linux oraz Compose v2.24 lub nowszy. Na Windows
uruchom Docker Desktop i zaczekaj na gotowość silnika. W katalogu głównym:

```powershell
Copy-Item .env.example .env
python -c "import secrets; print(secrets.token_hex(32))"
python -c "import secrets; print(secrets.token_hex(32))"
```

Wpisz wygenerowane wartości odpowiednio jako `POSTGRES_PASSWORD` i `JWT_SECRET`.
Używaj hasła szesnastkowego, bez znaków specjalnych adresu URL. `JWT_SECRET`
musi mieć co najmniej 32 znaki. Puste wartości zatrzymują Compose, zanim
powstaną kontenery. Ustaw również identyfikator modelu i wybranego dostawcę.

| Ustawienie | Znaczenie |
| --- | --- |
| `POSTGRES_PASSWORD` | Hasło użytkownika `miara` w bazie `miara`. |
| `JWT_SECRET` | Klucz podpisu tokenów; zmiana unieważnia dotychczasowe tokeny dostępu. |
| `API_PORT` | Port pętli zwrotnej hosta (`127.0.0.1`), domyślnie 8000. |
| `AI_BASE_URL` | LM Studio na hoście: `http://host.docker.internal:1234/v1`. |
| `AI_PROVIDER`, `AI_MODEL`, `AI_API_KEY` | Dotychczasowa konfiguracja modelu; OpenAI wymaga klucza. |

Pozostałe opcje serwera są przekazywane jawnie w `compose.yaml`; ich opis jest
w [README serwera](../server/README.md). LM Studio musi przyjmować połączenia
z sieci Dockera; w razie potrzeby włącz nasłuchiwanie na interfejsach sieciowych.
Na Linuksie mapowanie `host.docker.internal` zapewnia `host-gateway`.

`localhost` w API oznacza kontener API. Baza jest osiągalna pod nazwą `db`,
a LM Studio na komputerze gospodarza pod `host.docker.internal`. Port PostgreSQL
nie jest publikowany na hoście. API jest publikowane na `127.0.0.1`.
W aplikacji na emulatorze Androida użyj adresu `http://10.0.2.2:8000`.

Główny `.env` służy interpolacji Compose. `server/.env` służy natywnemu
uruchamianiu Pythona i nie jest kopiowany do obrazu. Nie używaj `docker compose
config` bez `--quiet` w logach udostępnianych innym: rozwija wartości sekretów.

## Obsługa

```powershell
docker compose config --quiet
docker compose up --build --detach --wait --wait-timeout 180
docker compose ps --all
docker compose logs --tail 100 server migrate
Invoke-RestMethod http://localhost:8000/health
Invoke-RestMethod http://localhost:8000/ready
docker compose stop
```

`/health` zwraca HTTP 200, gdy odpowiada proces. `/ready` wykonuje zapytanie do
bazy i zwraca HTTP 503 podczas jej niedostępności; nie zależy od dostępności AI.
Docker używa `/ready` jako healthchecku API. Oznaczenie `unhealthy` samo w sobie
nie restartuje kontenera; polityka `unless-stopped` dotyczy zakończenia procesu.

Po zmianie kodu lub migracji ponów `up --build --detach --wait`. Zwykłe
`docker compose restart server` nie buduje obrazu ani nie uruchamia migracji.

`docker compose down` usuwa kontenery i sieć, zachowując wolumen bazy.
`docker compose down --volumes` **usuwa również dane** — używaj wyłącznie
w jednorazowym środowisku testowym. Zmiana `POSTGRES_PASSWORD` w `.env` nie zmienia
hasła w już zainicjalizowanej bazie: wymaga skoordynowanej zmiany roli w PostgreSQL.
Wolumen zapewnia przetrwanie kontenera, ale nie zastępuje kopii zapasowej.

## GitHub Actions

Workflow `.github/workflows/ci.yml` uruchamia trzy niezależne zadania przy
`push`, `pull_request` oraz ręcznie (`workflow_dispatch`). Ma uprawnienia
`contents: read` i anuluje starsze wykonania dla tej samej gałęzi.

| Zadanie | Sprawdzany zakres |
| --- | --- |
| `contract` | Istniejące testy projektu OpenAPI i przykładów, Python 3.13. |
| `flutter` | Flutter 3.47.8, pobranie zależności zgodnie z lockfile, format, analiza i testy. |
| `server` | Budowa obrazu, migracja od pustej bazy, `pip check`, `alembic check`, testy sond i HTTP API. |

Testy serwera obejmują rejestrację, logowanie, odnowienie i unieważnienie sesji,
CRUD profilu, ponowienie operacji z tym samym kluczem idempotencji, konflikt
wersji i izolację kont. CI zatrzymuje też bazę, sprawdza odpowiedź 503 sondy
gotowości i odpowiedź 200 sondy procesu, następnie odtwarza kontener bazy
z tego samego wolumenu i potwierdza obecność utworzonych kont.

`tests/integration/.env.ci` zawiera jawne, jednorazowe dane testowe i celowo
niedostępny adres AI. CI nie wymaga sekretów repozytorium, prawdziwego modelu,
scrapingu ani płatnego API. Nie weryfikuje poprawności odpowiedzi rzeczywistego
modelu. Testy kontraktu sprawdzają dokument projektowy; nie dowodzą pełnej
zgodności obecnej implementacji z całym docelowym OpenAPI.

Odtworzenie części kontenerowej lokalnie (PowerShell):

```powershell
$env:COMPOSE_PROJECT_NAME = 'miara-ci'
$env:COMPOSE_ENV_FILES = 'tests/integration/.env.ci'
$env:MIARA_TEST_URL = 'http://127.0.0.1:18000'
docker compose up --build --detach --wait --wait-timeout 180
docker compose run --rm --no-deps migrate alembic check
docker compose run --rm --no-deps --env MIARA_RUN_QUEUE_INTEGRATION=1 --volume "${PWD}/tests/server:/tests:ro" server python -m unittest discover -s /tests -v
python -m unittest discover -s tests/integration -v
# Tylko dla tego jednorazowego projektu miara-ci:
docker compose down --volumes --remove-orphans
Remove-Item Env:COMPOSE_PROJECT_NAME, Env:COMPOSE_ENV_FILES, Env:MIARA_TEST_URL
```

Nie kieruj testów integracyjnych na bazę z rzeczywistymi danymi. Tworzą konta
i profil w podanej instancji API. Na GitHub wykonanie rozpocznie się po wysłaniu
tych plików do repozytorium. Publikacja obrazu, automatyczne wdrożenie on-premise,
TLS i kopie zapasowe pozostają osobnymi etapami konfiguracji środowiska.

Dokumentacja mechanizmów: [kolejność startu w Compose](https://docs.docker.com/compose/how-tos/startup-order/),
[konfiguracja flutter-action](https://github.com/subosito/flutter-action).

## Weryfikacja lokalna — 29 listopada 2026

- Zaliczono `docker compose config --quiet` z konfiguracją CI, parsowanie YAML,
  kontrolę składni zmienionych plików Pythona i `git diff --check`.
- Zaliczono 3 testy sond w `tests/server` na dostępnym Pythonie 3.15.
- Zaliczono `dart format --output=none --set-exit-if-changed app/lib app/test`
  oraz `dart analyze lib test` w `app/` (Dart 3.13.7).
- Nie uruchomiono budowy obrazu ani integracji PostgreSQL: lokalny silnik Docker
  Desktop nie udostępniał interfejsu `dockerDesktopLinuxEngine`.
- Narzędzie Flutter nie miało dostępu do pliku `bin/cache/lockfile` w SDK;
  pełne `flutter analyze` i `flutter test` pozostają do wykonania.
- Testy kontraktu były zablokowane przez lokalny moduł `rpds` skompilowany dla
  Pythona 3.14 przy dostępnym interpreterze 3.15. Próba pobrania zgodnych
  zależności była zablokowana przez brak rozwiązywania adresu PyPI.

Workflow używa świeżych środowisk z Pythonem 3.13 i przypiętym Flutterem.
Jego wynik z GitHub Actions będzie dostępny po wysłaniu zmian do repozytorium.

## Weryfikacja lokalna — 30 listopada 2026

- Compose z PostgreSQL 17 wystartował na pętli zwrotnej. Alembic potwierdził zgodność schematu. Przy zatrzymanej bazie `/health` zwrócił 200, a `/ready` zwrócił 503. Po odtworzeniu kontenera bazy liczba kont w testowym wolumenie pozostała taka sama.
- Przeszło 14 testów serwera, 9 testów HTTP z PostgreSQL i 10 testów OpenAPI. Najnowszy schemat został sprawdzony od pustej bazy w Compose oraz na bazie zawierającej wcześniejszy profil. Flutter 3.47.8 z Dartem 3.13.7 przeszedł analizę oraz 4 testy. Migracja profilu ze starszego schematu zachowała właściciela i wersję na osobnej bazie testowej.
- Lokalny obraz użył podczas instalacji zależności certyfikatów Windows przekazanych tymczasowo do BuildKit. Host potwierdził build debug APK 1.0.0+1 poza katalogiem synchronizowanym z OneDrive. Testowa instancja AVD pozostała w stanie `offline` z perspektywy ADB.
