# Miara

Klient Flutter (`app/`), API FastAPI (`server/`) i PostgreSQL.

## Uruchomienie serwera i bazy w Dockerze

Wymagane: Docker z silnikiem kontenerów Linux oraz Docker Compose v2.24+.
Polecenia wykonuj z katalogu głównego repozytorium.

```powershell
Copy-Item .env.example .env
```

W `.env` ustaw `POSTGRES_PASSWORD` i `JWT_SECRET`. Dla każdej wartości wygeneruj
osobny losowy ciąg, np. `python -c "import secrets; print(secrets.token_hex(32))"`.
Hasło bazy powinno być ciągiem szesnastkowym: trafia także do adresu połączenia.
Ustaw `AI_MODEL` zgodnie z identyfikatorem modelu w LM Studio. Konfiguracja
Compose jest oddzielna od `server/.env`, używanego przy natywnym uruchamianiu.

```powershell
docker compose config --quiet
docker compose up --build --detach --wait --wait-timeout 180
```

Na komputerze API jest dostępne pod <http://127.0.0.1:8000>, a dokumentacja pod <http://127.0.0.1:8000/docs>.

Na emulatorze Androida uruchom klienta z katalogu `app`:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Compose publikuje API wyłącznie na pętli zwrotnej komputera.
Brak dostępnego modelu nie blokuje startu API; obowiązuje istniejący mechanizm
szablonów awaryjnych. Szczegóły: [instrukcja kontenerów i CI](docs/kontenery-i-ci.md).

## Kontrola jakości

GitHub Actions sprawdza na każdym pushu i pull requeście:

- dokument OpenAPI i jego przykłady;
- formatowanie, analizę statyczną i testy Fluttera (SDK 3.47.8 / Dart 3.13.7);
- budowę obrazu serwera, migracje i zgodność schematu PostgreSQL;
- sondy stanu, HTTP API, CRUD profilu, idempotencję i izolację kont;
- awarię bazy i zachowanie danych po odtworzeniu kontenera z istniejącego wolumenu.

CI korzysta z jednorazowych danych testowych i działa bez kluczy usług AI.
Nie publikuje obrazu ani nie wdraża zmian na serwerze docelowym.

## Dokumentacja

- [API i uruchomienie bez Dockera](server/README.md)
- [Kontenery, konfiguracja i CI](docs/kontenery-i-ci.md)
- [Dokumentacja projektu](docs/README.md)
