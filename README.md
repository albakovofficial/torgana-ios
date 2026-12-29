# Торгана для iPhone

Приложение площадки объявлений [torgana.ru](https://torgana.ru) для App Store — целиком родное, на SwiftUI (Swift 6).
Данные — те же `/api/…`, что у сайта. Есть то, чего нет у сайта в браузере: push-уведомления, «Войти с Apple», системное
«Поделиться», число непрочитанных на значке, ссылки torgana.ru сразу в приложении, пароли из «Связки ключей».

- Bundle ID `ru.torgana.app`, iPhone, iOS 17+, светлая и тёмная тема, портрет.
- Mac не нужен: проект собирается на GitHub Actions. Файла `.xcodeproj` в репозитории нет — его создаёт
  [XcodeGen](https://github.com/yonaskolb/XcodeGen) из `project.yml`.
- Как устроено, как собирать и проверять — в [HANDOFF.md](HANDOFF.md). История — в [docs/HISTORY.md](docs/HISTORY.md),
  тексты «Что нового» — в [WHATS_NEW.md](WHATS_NEW.md).

На Mac (если появится): `brew install xcodegen && xcodegen generate && open Torgana.xcodeproj`.

## Что сделать в Apple (после активации Apple Developer)

1. **Team ID** — developer.apple.com → Membership details. Нужен для секрета `APPLE_TEAM_ID` и ключа push (п. 5).
2. **Ключ App Store Connect API** — appstoreconnect.apple.com → Users and Access → Integrations → App Store Connect API →
   Team Keys → «+», роль **Admin** (нужна, чтобы сборка сама создавала сертификаты и профили). Скачать `.p8` (даётся один раз),
   записать Key ID и Issuer ID.
3. **Секреты GitHub** — репозиторий → Settings → Secrets and variables → Actions:
   `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (весь текст файла `.p8`).
4. **Карточка приложения** — App Store Connect → Apps → «+» → New App: iOS, название «Торгана», язык русский,
   Bundle ID `ru.torgana.app` (если его нет в списке — сначала запустить выпуск в TestFlight, сборка создаст App ID сама,
   или создать вручную в Certificates, Identifiers & Profiles с Push Notifications, Sign in with Apple, Associated Domains).
5. **Ключ APNs для push** — Certificates, Identifiers & Profiles → Keys → «+» → Apple Push Notifications service.
   `.p8`, Key ID и Team ID — на сайте в «Модерация → Настройки → Приложение iPhone» (не в этот репозиторий).
   Там же кнопка «Проверить на моём iPhone». С ключом сайт сам отдаёт файл Universal Links
   `https://torgana.ru/.well-known/apple-app-site-association` (Team ID берётся из ключа).

## Перед отправкой на проверку

- Скриншоты iPhone 6,9" (1320×2868 или 1290×2796) — 3–10 штук.
- Ссылка на политику конфиденциальности, анкета «App Privacy», возрастной рейтинг (новая анкета с 2026 г.).
- Тестовый аккаунт для проверяющего (логин/пароль) — в App Review Information.
- В заметках для проверяющего — что приложение родное: push, «Войти с Apple», «Поделиться», ссылки в приложение.
- Иконка `AppIcon.png` — знак Торганы на фирменном градиенте, 1024×1024 без прозрачности.
