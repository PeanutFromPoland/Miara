# Miara API

Serwer MVP w Pythonie/FastAPI z bazą PostgreSQL, migracją Alembic, trwałymi
sesjami odnawialnymi, izolacją kont, CRUD profilu/planu/dziennika i asynchronicznymi
zadaniami wyszukiwania. Schemat OpenAPI jest generowany przez FastAPI pod `/docs`.

## Uruchomienie

Serwer i PostgreSQL można też uruchomić wspólnie z katalogu głównego:
zobacz [instrukcję kontenerów i CI](../docs/kontenery-i-ci.md).

Wymagane są Python 3.11+ oraz PostgreSQL. Serwer nie tworzy schematu po cichu:
najpierw zastosuj migrację.

```powershell
cd server
py -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
# Ustaw DATABASE_URL, JWT_SECRET i działający AI_PROVIDER / AI_MODEL / AI_BASE_URL.
alembic upgrade head
uvicorn app.main:app --host 127.0.0.1 --reload
```

`/health` sprawdza dostępność procesu. Przy starcie aplikacja sprawdza `/models`
wybranego dostawcy AI, ale niedostępność modelu nie blokuje uruchomienia API.
`/ready` dodatkowo sprawdza połączenie z bazą i zwraca HTTP 503 przy jej
niedostępności; korzysta z niego healthcheck kontenera.
Wyszukiwanie przepisów, które wymaga ekstrakcji, zwraca wtedy niekompletny szablon
oznaczony `model_status: "fallback_template"` i ostrzeżenie
`MODEL_FALLBACK_TEMPLATE`. Szablon nie dopowiada składników ani wartości
żywieniowych; wymaga uzupełnienia danych ze źródła.

## Konfiguracja

- `DATABASE_URL` — PostgreSQL, np. `postgresql+psycopg://user:pass@host:5432/miara`.
- `JWT_SECRET` — losowy sekret o długości co najmniej 32 znaków.
- `ACCESS_TOKEN_MINUTES` — czas życia tokenu dostępu (domyślnie 15 minut).
- `SEARCH_TIMEOUT_SECONDS` — limit wyszukiwania (maksymalnie 300 sekund).
- `SEARCH_RETENTION_DAYS` — retencja statusu i wyników, ustalona na 30 dni.
- `AI_PROVIDER` — `openai` albo `lm_studio`; oba interfejsy korzystają z API zgodnego z OpenAI.
- `AI_BASE_URL`, `AI_MODEL`, `AI_API_KEY` — adres, model i opcjonalny klucz dostawcy.
- `RECIPE_DISCOVERY_URL` — opcjonalny adres adaptera wyszukiwania. Adapter przyjmuje kryteria JSON i zwraca `{ "results": [...], "warnings": [] }`.
- `RECIPE_DISCOVERY_API_KEY` — opcjonalny klucz adaptera wyszukiwania.
- `RECIPE_SOURCE_TERMS_CONFIRMED` — wymagane `true` przed włączeniem dowolnego adaptera AniaGotuje, po potwierdzeniu zakresu użycia.
- `SOURCE_CONTENT_PROCESSING_ALLOWED` — domyślnie `false`. Zezwala na użycie treści tylko przy potwierdzonej podstawie dla konkretnego kandydata.
- `GOOGLE_CLIENT_ID` — opcjonalny identyfikator klienta do weryfikacji dotychczasowego logowania Google.
- `FIREBASE_PROJECT_ID` — opcjonalny identyfikator projektu obsługiwanego przez Firebase Admin SDK. Gdy jest ustawiony, klient przesyła Firebase ID token, a dotychczasowe endpointy sesji są wyłączone. SDK korzysta z Application Default Credentials. Tryb emulatora wymaga osobnego identyfikatora zaczynającego się od `demo-`.

Jeśli nie ustawiono `RECIPE_DISCOVERY_URL`, wbudowany adapter odczytuje sitemapę,
na bieżąco sprawdza `robots.txt`, respektuje `noindex`, ogranicza częstotliwość
żądań i zapisuje wyłącznie tytuł, URL oraz datę. Adapter wyszukiwania ma zwracać
kandydatów z `title`, `source.url`, `usage_status`
i opcjonalnym `extraction_input` (tymczasowy tekst strony). Obsługiwane źródło
jest ograniczone do HTTPS na `aniagotuje.pl`. Należy przestrzegać aktualnego
`robots.txt`, warunków serwisu, limitów i zasad użycia treści. Bez statusu
`licensed`, `permitted` lub `legal_basis_confirmed` trwale zapisywane są tylko
tytuł, URL, domena i data odczytu. AI może normalizować podane fakty, ale nie może
dopowiadać ilości, konwersji ani wartości żywieniowych. Konwersja do g/ml wymaga
`conversion_basis`; szacunki liczy wyłącznie moduł serwera z migawek produktu.

## Zaimplementowane zasoby

- Sesje: `POST /v1/auth/register`, `/login`, `/google`, `/refresh`, `/logout`, `GET /v1/me`.
- Profil: pełny CRUD pod `/v1/profile`.
- Firebase: `POST /v1/auth/firebase/session` przygotowuje konto i zwraca jego identyfikator. Następne żądania używają aktualnego ID tokenu. Istniejące konto można powiązać przez `POST /v1/auth/firebase/link` po ponownym logowaniu do Firebase i przedstawieniu dotychczasowego hasła lub zgodnego, zweryfikowanego identyfikatora Google. Powiązanie zachowuje identyfikator konta i profil.
- Przepisy i wyszukiwanie: `/v1/recipe-searches`, `/v1/recipes/{version_id}`,
  warianty, odczyt oszacowania i korekta dopasowania składnika.
- Plan i dziennik: dzienne odczyty oraz pełny CRUD wpisów pod `/v1/plan` i
  `/v1/diary`. Odczyt dnia zwraca historyczny `goal` oraz `known_totals` i `missing_counts` osobno dla kcal i makro. Zmiana celu może podać `goal_effective_from` jako lokalną datę z kolejki offline.

Prywatne mutacje wymagają `Authorization: Bearer ...` i nagłówka
`Idempotency-Key: <UUID>`. `PATCH` przekazuje `version` w treści, a `DELETE` w zapytaniu URL. Dotychczasowe żądania `DELETE` z wersją w treści są nadal obsługiwane. Błędy zwracają
`code`, bezpieczny `message`, opcjonalne `details` oraz `request_id`.

## Synchronizacja konta

- `GET /v1/sync/changes` bez kursora zwraca stronicowaną migawkę profilu, historii celów, planu i dziennika. Kolejne strony pobiera się z `next_cursor`. Ostatnia strona zwraca `sync_cursor` używany do następnego odczytu zmian.
- Kursory mają ważność 30 dni i działają w obrębie jednego konta. Po `410 SYNC_CURSOR_EXPIRED` klient pobiera nową migawkę i ponownie uzgadnia lokalną kolejkę. Zmiany wprowadzane podczas odczytu migawki są uwzględniane też w następnym przyroście.
- `GET /v1/operations/{operation_id}` rozstrzyga, czy serwer przyjął operację. Zapis zasobu, potwierdzenia i zmiany odbywa się w jednej transakcji. Po usunięciu zasobu pozostaje znacznik i minimalne potwierdzenie. Poprzednie odpowiedzi z treścią tego zasobu są usuwane. Ponowienie wcześniejszego zapisu usuniętego zasobu zwraca `409 RESOURCE_DELETED`.
- Odczyt bieżącej wersji przy konflikcie obejmuje `GET /v1/profile`, `GET /v1/plan/entries/{id}` i `GET /v1/diary/entries/{id}`.

## Granice obecnego MVP

Projekt wybrał źródła danych żywieniowych i lokalny OCR. Adapter żywieniowy oraz OCR są w backlogu. Bez migawek wartości API zwraca szacunek częściowy. Przy wyłączonym źródle zadanie wyszukiwania kończy się kodem `SOURCE_UNAVAILABLE`. T-30 obejmuje podłączenie serwerowej synchronizacji we Flutterze. T-31 obejmuje usuwanie całego konta.
