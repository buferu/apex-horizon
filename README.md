![Apex Horizon](docs/horizon.svg)

[![CI](https://github.com/buferu/apex-horizon/actions/workflows/ci.yml/badge.svg)](https://github.com/buferu/apex-horizon/actions/workflows/ci.yml)
[![Preview](https://img.shields.io/badge/preview-1.2.0-1e222a)](CHANGELOG.md)
[![Code license](https://img.shields.io/badge/code-PolyForm%20Noncommercial-1e222a)](LICENSE-CODE)
[![Art license](https://img.shields.io/badge/art-CC%20BY--NC--SA%204.0-1e222a)](LICENSE-ASSETS)

[Русский](#запуск) · [English](#quick-start) · [Architecture](docs/architecture.md) · [QA](docs/verification.md) · [Assets](assets/CREDITS_AND_LICENSES.md)

**Предварительная сборка для локальных испытаний.** В гараже доступны три вымышленные машины и три двигателя. Два фрагмента дорожной сети построены по данным OpenStreetMap. [Предварительные версии для скачивания](https://github.com/buferu/apex-horizon/releases) содержат MSI, ZIP, универсальный APK и SHA-256. Для сборки из исходников откройте [инструкцию](docs/architecture.md).

![Гараж с выбором автомобиля](docs/garage.png)

## Запуск

В рабочем каталоге запустите `dist/windows/ApexHorizon.exe` или распакуйте весь архив Windows в отдельную папку. Для работы нужны файлы PCK и DLL из той же папки. Для Android предназначен тестовый Universal APK с отладочной подписью. Приложение использует Vulkan. Покупки, учётная запись и доступ к сети не требуются.

1. Выберите автомобиль в гараже. В разделе «Осмотр» вращайте камеру и нажимайте на метки дверей, салона, капота и багажника. Откройте капот, смените мотор и удерживайте газ. Игра запомнит цвет и двигатель для каждой машины.
2. Выберите «За руль», район и условия. Новый заезд заменит предыдущую позицию в этом районе при сохранении. «Продолжить» возвращает машину на сохранённое место. Восстановятся также автомобиль, время суток и влажность дороги.
3. В гараже откройте «Номера». Выберите оформление, введите номер и нажмите «Установить». Выйдите кнопкой «Назад», чтобы отменить изменения.
4. По умолчанию активен русский язык. Кнопка EN переключает интерфейс без перезапуска.

| Действие | Windows | Android |
| --- | --- | --- |
| Газ и задний ход | W / S или стрелки | Правая педаль газа и отдельная кнопка заднего хода |
| Поворот | A / D или стрелки | Стрелки слева |
| Тормоз | Пробел | Левая педаль |
| Вернуться на дорогу | R | Кнопка со стрелкой |
| Камера | C | Камера |
| Пауза и сохранение | Esc | Пауза |

На первом подключённом геймпаде левый стик управляет рулём, RT и LT задают газ и задний ход, A тормозит, Y меняет камеру, X возвращает на дорогу, Start открывает паузу. Физический контроллер пока не проверен. Вне застроенной области используйте R. Мир ограничен данными двух фрагментов OSM. При касании фасада машина может скользить вдоль стены. Деформация кузова пока не моделируется.

## Quick start

[Download a preview](https://github.com/buferu/apex-horizon/releases). This offline preview features three fictional vehicles adapted from CC0 models, three interchangeable engines, two small road networks near Khimikov Avenue and Daiichi Keihin, a garage, two weather controls and per-map SQLite saves. Use the top-right language control for English. Extract the complete Windows ZIP and run ApexHorizon.exe. The Android preview uses a debug signature and contains three native ABIs. It has not been tested on hardware.

Drive with WASD, brake with Space, recover with R, toggle the cockpit with C and pause with Esc. Garage orbit uses drag and mouse wheel. Open Plates to preview regional and custom registrations. The settings tabs control graphics, driving assists and audio. Saves live in Godot's user data folder. The QUIC research server is separate from the driving client.

## Performance and testing

| Area | Preview coverage | Outstanding measurement |
| --- | --- | --- |
| Vehicle dynamics | Fixed 120 Hz simulation, nine powertrain combinations | Frame times under sustained load |
| Windows | Forward+ viewport on Intel UHD 610 | Percentiles and memory peak |
| Android | Three native ABIs, landscape layouts rendered on Windows | Device FPS, battery and thermal profile |
| Server | Local QUIC room isolation | Concurrent users and CPU per node |

The [architecture and build guide](docs/architecture.md) covers the data pipeline, Windows and Android packaging, and loopback server tests. The client currently runs offline. See [verification](docs/verification.md) for known gaps and [contributing](CONTRIBUTING.md) to submit changes.

## Development

Use PowerShell 7, Rust stable with MSVC, Godot 4.8, Python 3.11+ with NumPy and the [build instructions](docs/architecture.md). Local tools are isolated in the ignored .local directory. The checked-in GLB, maps, fonts and environment maps work offline.

```powershell
$env:RUSTFLAGS = "-D warnings"
cargo fmt --all -- --check
cargo check --workspace --locked
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo test --workspace --locked
cargo run --locked -p i18n_check
./tools/check.ps1
& .local/Godot_v4.8-stable_win64_console.exe --path .
```

[PolyForm Noncommercial 1.0.0 for original code](LICENSE-CODE) · [CC BY-NC-SA 4.0 for original artwork](LICENSE-ASSETS). Third-party works and geographic data retain their own [licenses and attribution](assets/CREDITS_AND_LICENSES.md).
