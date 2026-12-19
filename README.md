# Apex Horizon

[Русский](#запуск) · [English](#quick-start) · [Architecture](docs/architecture.md) · [QA](docs/verification.md) · [Assets](assets/CREDITS_AND_LICENSES.md)

**Предварительная сборка для локальных испытаний.** Этапы из [инженерного задания](prompts/prompt.md) выполнены частично. Публикации v1.0.0 нет. Текущая версия в Cargo.toml служит основой для имён файлов.

## Запуск

В рабочем каталоге запустите `dist/windows/ApexHorizon.exe` или распакуйте весь архив Windows в отдельную папку. Для работы нужны файлы PCK и DLL из той же папки. Для Android предназначен тестовый Universal APK с отладочной подписью. Приложение использует Vulkan. Покупки, учётная запись и доступ к сети не требуются.

1. В гараже поверните камеру мышью, откройте двери, смените цвет и включите свет. Удерживайте «Двигатель», чтобы поднять обороты.
2. Выберите «За руль», район и условия. Новый заезд заменит предыдущую позицию в этом районе при сохранении. «Продолжить» возвращает машину на сохранённое место. Время суток и влажность берутся из меню перед выездом.
3. По умолчанию активен русский язык. Кнопка EN переключает интерфейс без перезапуска.

| Действие | Windows | Android |
| --- | --- | --- |
| Газ и задний ход | W / S или стрелки | Правая педаль газа |
| Поворот | A / D или стрелки | Стрелки слева |
| Тормоз | Пробел | Левая педаль |
| Вернуться на дорогу | R | Кнопка со стрелкой |
| Камера | C | Камера |
| Пауза и сохранение | Esc | Пауза |

Задний ход с экрана пока недоступен. Вне застроенной области используйте R. Мир ограничен данными двух фрагментов OSM. У фасадов пока нет коллизий.

## Quick start

This offline preview features a single fictional fastback derived from a CC0 Blender model, two small road networks near Khimikov Avenue and Daiichi Keihin, a garage, two weather controls and per-map SQLite saves. Use the top-right language control for English. Extract the complete Windows ZIP and run ApexHorizon.exe. The Android preview uses a debug signature and contains three native ABIs. It has not been tested on hardware.

Drive with WASD, brake with Space, recover with R, toggle the cockpit with C and pause with Esc. Garage orbit uses drag and mouse wheel. Saves live in Godot's user data folder. The QUIC research server is separate from the driving client.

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
