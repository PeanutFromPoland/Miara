# Miara — aplikacja Flutter

Klient API opisany w `../docs/kontrakt-api.md`. Backend FastAPI znajduje się w `../server`.

## Uruchomienie na emulatorze Androida

Komendy Fluttera uruchamiaj w katalogu `app`, gdzie znajduje się `pubspec.yaml`:

```powershell
cd app
flutter doctor -v
flutter pub get
flutter emulators
# Jeśli żaden emulator jeszcze nie działa:
flutter emulators --launch Medium_Phone
flutter devices
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

`Medium_Phone` i `emulator-5554` to identyfikatory na tym komputerze. Jeśli lista
pokazuje inne, użyj ich w poleceniach. W VS Code otwartym na katalogu TeMo
wybierz emulator jako urządzenie i konfigurację **Miara — Flutter**, a następnie F5.

Sprawdzona konfiguracja to AVD Pixel 6 z obrazem Google APIs x86_64 dla
Androida 35. Na testowym komputerze ten profil uruchomiono z
`-gpu swiftshader_indirect -no-snapshot`. APK 1.0.0+3 łączy się z API
pod adresem `10.0.2.2:8000`, kiedy FastAPI słucha na `127.0.0.1:8000`
na komputerze. Użyto Fluttera 3.47.8, Pythona 3.13.18 w kontenerze i PostgreSQL 17.12.
Obraz Androida 36.1 na tym stanowisku wielokrotnie restartował SurfaceFlinger podczas rozruchu.

Do sprawdzenia kodu i ekranów:

```powershell
flutter analyze
flutter test
```

### Windows i OneDrive

Gdy projekt znajduje się w OneDrive, Gradle przechowuje pliki robocze Androida
w `%LOCALAPPDATA%\Miara\build\<identyfikator-projektu>`. Zapobiega to błędom
`cleanMergeDebugAssets / Unable to delete directory`, gdy synchronizowane katalogi
otrzymują atrybut `ReadOnly`. Gotowe APK/AAB są kopiowane do `app/build/app/outputs`,
gdzie oczekuje ich Flutter. Zwykłe `flutter run` i uruchamianie przez F5 nadal działają.
Poza OneDrive używany jest standardowy katalog `build`.

## Odczyt etykiety aparatem (T-22/T-33)

W **Dzienniku** przycisk **Skanuj etykietę** otwiera odczyt tabeli wartości odżywczych.
Zdjęcie można zrobić aparatem albo wybrać z telefonu. Tekst rozpoznaje lokalnie
ML Kit Text Recognition z modelem łacińskim dołączonym do APK, więc pierwszy odczyt
działa bez internetu. Parser (`lib/label/label_reading.dart`) wyszukuje energię, tłuszcz,
węglowodany i białko oraz jednostkę odniesienia (100 g / 100 ml). Czego nie odczyta,
zostaje puste, czyli „brak danych”, a nie zero.

Przed zapisem użytkownik poprawia wartości i podaje zjedzoną ilość: bezpośrednio albo
jako zawartość opakowania i zjedzoną część (`1/2`, `0,5`, `50%`). Wpis trafia do dziennika
z `origin: "label"` dopiero po zatwierdzeniu. Szkic pól (bez zdjęcia) zapisuje się w SQLite
per konto i wraca po restarcie. Zatwierdzenie zapisuje wpis i usuwa szkic w jednej transakcji.
Odrzucenie lub wylogowanie usuwa szkic. Robocza kopia zdjęcia w cache aplikacji jest kasowana
zaraz po odczycie. Oryginał w galerii pozostaje bez zmian, a do serwera nie trafia żaden obraz.

Uprawnienie `CAMERA` jest pytane przy pierwszym **Zrób zdjęcie**. Po odmowie można wybrać
zdjęcie z telefonu albo wpisać wartości ręcznie. Na emulatorze kamerę tylną ustaw w AVD
Managerze na *VirtualScene* lub *Emulated*, albo wgraj zdjęcie etykiety do galerii
(przeciągnij plik na okno emulatora) i użyj **Wybierz z telefonu**.

## Adres serwera

Adres API podaj przy uruchomieniu lub kompilacji przez `API_BASE_URL`:

```powershell
flutter run --dart-define=API_BASE_URL=https://adres-twojego-serwera
```

Serwer musi być dostępny z urządzenia. Kontrakt wymaga HTTPS.

Przy lokalnym debugowaniu uruchom backend według `../server/README.md`, a potem:

```powershell
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

W emulatorze `10.0.2.2` wskazuje komputer gospodarza; `localhost` wskazuje sam
emulator ([dokumentacja Androida](https://developer.android.com/studio/run/emulator-networking-address)).
Konfiguracja VS Code **Miara — Android + lokalne API** przekazuje ten adres.
Wariant debug dopuszcza HTTP dla `10.0.2.2`, `127.0.0.1` i `localhost`;
wydanie produkcyjne wymaga HTTPS. Sam interfejs uruchomi się bez API, ale
logowanie i wyszukiwanie na serwerze wymagają działającego backendu.

W **Profilu** można założyć konto w lokalnym API, zalogować się hasłem i edytować cel żywieniowy oraz alergeny. Po zalogowaniu **Dziś**, **Plan** i **Dziennik** wyświetlają dane tego konta. Z **Odkrywaj** można przejść do przepisu i dodać go do planu. Zapis spożycia z planu tworzy samodzielny wpis w dzienniku.

Na Androidzie poświadczenia przechowuje bezpieczny magazyn systemu. SQLite przechowuje dane i kolejkę konta oraz ostatnie wyniki i otwarte szczegóły przepisów. Zmiany zapisują się od razu na urządzeniu. Otwarta aplikacja synchronizuje je po starcie, po powrocie na pierwszy plan, co 20 sekund i na żądanie. Zwykła utrata sieci pozwala dalej pracować na danych lokalnych.

Testy Fluttera obejmują SQLite i utratę odpowiedzi serwera. Test z rzeczywistym API tworzy dane na osobnej, lokalnej instancji testowej.

```powershell
$env:MIARA_TEST_API = 'http://127.0.0.1:18006'
flutter test test/account_sync_test.dart
```

Opcjonalna zmienna `MIARA_TEST_RECIPE` rozszerza próbę o plan i zapis spożycia. Powinna wskazywać identyfikator syntetycznego przepisu z lokalnej bazy testowej użytej przez test.

## Logowanie z lokalnym Firebase Auth Emulatorem

Z katalogu repozytorium uruchom Firebase CLI w osobnym terminalu.

```powershell
firebase emulators:start --only auth --project demo-miara --config tests/integration/firebase.json
```

W drugim terminalu uruchom testowy backend i PostgreSQL.

```powershell
$env:FIREBASE_PROJECT_ID = 'demo-miara'
$env:API_PORT = '18011'
docker compose --env-file tests/integration/.env.ci -p miara-firebase-demo -f compose.yaml -f tests/integration/compose.firebase.yaml up -d --build --wait
```

Z katalogu `app` uruchom Fluttera na emulatorze Androida.

```powershell
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:18011 --dart-define=FIREBASE_PROJECT_ID=demo-miara --dart-define=FIREBASE_AUTH_EMULATOR_URL=http://10.0.2.2:19099
```

Linki weryfikacyjne i do zmiany hasła pojawiają się w terminalu Firebase CLI. Po potwierdzeniu adresu zaloguj się w Profilu. Jeśli adres należy już do lokalnego konta Miary, formularz poprosi o jego dotychczasowe hasło. Połączenie wykorzystuje istniejący identyfikator konta i jego dane. [Firebase Auth Emulator](https://firebase.google.com/docs/emulator-suite/connect_auth)

Bez parametrów Firebase aplikacja korzysta z lokalnych endpointów logowania Miary. Trwałe poświadczenia obu trybów są rozdzielone.

Próba z lokalnym FastAPI i Firebase Auth Emulatorem jest dostępna z katalogu `app`.

```powershell
$env:MIARA_FIREBASE_TEST_API = 'http://127.0.0.1:18011'
$env:MIARA_FIREBASE_TEST_AUTH = 'http://127.0.0.1:19099'
flutter test test/firebase_session_test.dart
```

Tryb z rzeczywistym Firebase wymaga identyfikatora projektu i klucza API w parametrach `FIREBASE_PROJECT_ID` i `FIREBASE_API_KEY` oraz tego samego projektu w konfiguracji backendu. Opcja Google na Androidzie wymaga dodatkowo `FIREBASE_GOOGLE_SERVER_CLIENT_ID` z klientem OAuth typu Web i rejestracji podpisu APK dla pakietu aplikacji w tym projekcie. [Firebase Auth REST API](https://firebase.google.com/docs/reference/rest/auth) · [Konfiguracja Google Sign-In na Androidzie](https://pub.dev/packages/google_sign_in_android#integration)
