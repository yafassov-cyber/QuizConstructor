# Квиз-конструктор

Приложение для создания квизов и проведения игр на телевизоре, телефонах участников и в зале с несколькими экранами.
Требования описаны в `TZ_Xcode.md` (раздел 14 — этапы).

**Как собрать и запустить по шагам — в [ЗАПУСК.md](ЗАПУСК.md).**

## Что готово

| Этап | Статус |
|---|---|
| 1. Каркас и дизайн-система | ✅ Пакет `QuizKit`, модели SwiftData, цвета, шрифты (Unbounded, Inter, JetBrains Mono — OFL), компоненты с Previews; таргеты `QuizMaker` (iOS/iPadOS/macOS) и `QuizHall` (tvOS) |
| 2. Библиотека и форма запроса | ✅ Библиотека (список, пустое состояние, «Играть / Дублировать / Удалить»), форма с валидацией, `distribute()` с тестами |
| 3. Обмен с Claude | ✅ `PromptBuilder`, экран обмена (копировать запрос / открыть Claude / вставить ответ / импорт .json), парсер и валидатор с отчётом, протокол `QuestionGenerator` + `ClipboardClaudeGenerator` |
| 4. Утверждение и медиа | ✅ Экран утверждения (счётчик «Выбрано X из M», подсказки по типам, фильтры, «Только с недостающими медиа»), редактирование всех полей, «Заменить» через Claude, медиа: картинки (медиатека, файл, перетаскивание, вставка; сжатие до 1920 px, HEIC), аудио и видео с обрезкой фрагмента и предпрослушиванием; видео без звука не принимается |
| 5. Экраны вопросов и «Семья у ТВ» | ✅ Пять экранов вопросов в `QuizKit` (общие для Mac, iPad и Apple TV, холст 16:9), `GameEngine` (фазы, таймер с паузой, показ ответа после каждого или в конце, таблица каждые 10 вопросов, ручной счёт команд), экран «Как играем?», настройка игры, пульт ведущего, экран зала на внешнем дисплее (iPhone/iPad — HDMI или AirPlay, Mac — отдельное окно), фрагменты аудио и видео по команде ведущего, сохранение итоговой таблицы |
| 6. «Сотрудники» | ✅ Игровой сервер в `QuizKit/Network` на Network.framework (HTTP/1.1, WebSocket RFC 6455, Range-запросы для медиа — всё на одном порту, без сторонних пакетов), Bonjour `_quizhall._tcp`, код комнаты; страница игрока `/play` (вход, ожидание, вопрос, «Ответ принят», результат, итоги, переподключение через localStorage); на пульте — QR-код, ссылка, игроки со статусами «в сети / ответил», экраны зала с готовностью, переключатель «Звук на этом устройстве»; очки начисляются автоматически (+ бонус за скорость) |
| 7. «Кафе» и Apple TV | ✅ Капитаны команд (одна команда — один телефон; замена капитана, если прежний отключился), приложение `QuizHall` для tvOS: поиск ведущих по Bonjour, WebSocket-клиент, предзагрузка медиа с отчётом о готовности, проигрывание фрагментов на месте по команде ведущего; страница `/hall` для браузера смарт-ТВ |

Заодно написаны и покрыты тестами `AnswerChecker` (проверка текстовых ответов) и `GameSettings` (раздел 9.4).

### Как подключаются устройства

- **Телефоны игроков** сканируют QR-код на пульте → `http://<IP ведущего>:8080/play?room=<код>`. Телефоны и ведущий — в одной сети Wi‑Fi.
- **Apple TV** — приложение «Квиз · Зал» находит ведущего само (если ведущий один, подключается без выбора). Кнопка Menu — назад к списку.
- **Смарт-ТВ без Apple TV** — открыть в браузере телевизора ссылку «Экраны зала» с пульта (`/hall?room=<код>`). Если браузер блокирует автозвук, на экране появится кнопка «Включить звук».
- Звук фрагментов играет одно устройство: при подключении первого экрана зала звук переходит на него, пульт показывает видео без звука. Вернуть звук на пульт — переключателем «Звук на этом устройстве».

### Что проверено, а что нет

- Логика (`QuizKit` без SwiftUI): 86 тестов Swift Testing, проходят на Linux (Swift 6.2, строгая конкурентность, без предупреждений).
- Страницы `/play` и `/hall` прогнаны в headless Chromium на настоящих сообщениях движка: вход, ответ, все типы вопросов, показ ответа, итоги — без ошибок JS.
- SwiftUI-экраны, сервер на Network.framework, QR-код, AVFoundation/ImageIO и приложения `QuizMaker`/`QuizHall` **ещё ни разу не компилировались** — нужен Xcode 26 на Mac. Первая сборка почти наверняка покажет мелкие ошибки компиляции.

## Как открыть в Xcode

### Вариант А — XcodeGen (быстрее)

```bash
brew install xcodegen
```

```bash
cd QuizConstructor && xcodegen generate && open QuizConstructor.xcodeproj
```

В Signing & Capabilities обоих таргетов выберите свою команду.

### Вариант Б — вручную

1. Xcode → File → New → Project → **Multiplatform → App**, имя `QuizMaker`, Storage: None. Удалите созданные `ContentView.swift` и `QuizMakerApp.swift`.
2. Перетащите папку `QuizMaker/` в проект (Create groups, таргет QuizMaker).
3. File → Add Package Dependencies → Add Local… → папка `QuizKit`. Добавьте библиотеку `QuizKit` в таргет.
4. File → New → Target → **tvOS → App**, имя `QuizHall`. Замените его файлы содержимым папки `QuizHall/`, подключите `QuizKit`.
5. В Info таргетов добавьте `NSLocalNetworkUsageDescription` и `NSBonjourServices` = `_quizhall._tcp` (значения — в `project.yml`). На macOS включите App Sandbox: Incoming/Outgoing Connections и User Selected File (Read Only).

## Тесты

Логика живёт в `QuizKit` и тестируется без UI (Swift Testing):

```bash
cd QuizConstructor/QuizKit && swift test
```

В Xcode — схема `QuizMaker` → Product → Test (⌘U), либо схема пакета `QuizKit`.

## Структура

```
QuizKit/                    Swift Package: логика, модели, дизайн-система
  Sources/QuizKit/
    Models/                 QuestionType, Difficulty, QuestionDraft, модели SwiftData
    Generation/             distribute, RequestForm, PromptBuilder, ResponseParser, QuestionGenerator
    Review/                 ReviewSummary (счётчики, решение о сохранении), QuestionValidator
    Media/                  ImageProcessor, MediaInspector, ClipRange, MediaFileCache
    Game/                   GameEngine, HallState, GameSettings, AnswerChecker
    QuestionViews/          экран зала: рамка вопроса, 5 компоновок, таблица, ожидание
    DesignSystem/           QZColor, QZFont, компоненты
    Resources/Fonts/        шрифты и лицензии OFL
  Tests/
    QuizKitTests/           unit-тесты
    Fixtures/               sample_response.json — 45 вопросов «Фильмы · Сериалы 2000-х»
QuizMaker/                  приложение iOS / iPadOS / macOS
QuizHall/                   приложение tvOS (экран зала)
project.yml                 описание проекта для XcodeGen
```
