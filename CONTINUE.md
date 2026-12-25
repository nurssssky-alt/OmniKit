# CONTINUE

Состояние на 2026-12-21 (после `26c1fc2`). Эксперимент: запуск Claude на
iPad6,4 / iPadOS 16.7.16 через launchpatch-цепочку и самодельные
Swift-карриеры (`/var/jb/tmp/np/*.dylib`). Подробности — в `docs/research/device/`.

## Что уже работает

- dyld, `libobjc` map_images, `+initialize`, загрузка бандла SnowBoard, GCD-потоки.
- `libCore.dylib`: реальные тела metadata-точек входа, `swift_conformsToProtocol2`,
  `swift_getOpaqueTypeConformance2`, `swift_getOpaqueTypeMetadata2`,
  extended function-type metadata, typed-throw hook, 12 Array AnyObject
  специализаций, Never Codable witnesses, `__StaticArrayStorageCN`,
  `String._validate`.
- `libSwiftUIc.dylib`: `LazyState` и `Bindable` metadata настоящие (были zero-stubs).
- base-patch SG_READ_ONLY (фикс SIGBUS в `__objc_protorefs`), TAPI-reexports
  (фикс SIGILL в `bzero`).

## Текущая точка отказа

`docs/research/device/claude-slowalloc-trap-2026-12-21.md`:

```
swift_slowAlloc.cold.1  <- trap "Could not allocate memory"
  swift_slowAlloc
  MetadataAllocator::Allocate
  _getWitnessTable
  TargetProtocolConformanceDescriptor::getWitnessTable
  swift_conformsToProtocolMaybeInstantiateSuperclasses
  swift_conformsToProtocol
  Claude+0x4bf28
```

Плюс до этого на главном потоке: `swift_getAssociatedTypeWitnessSlowImpl ->
swift::fatalError` из настоящего `SwiftUI+0x24700`.

Оба — нехватка Swift-6-конформансов SwiftUI-протоколов, которые iOS 16.7
runtime не может построить.

## Что дальше (по порядку)

1. **Разобрать `Claude+0x4bf28`** — какой протокол запрашивается и для какого
   типа. Это реальный вход в проблему; без него любые правки — догадки.
2. **Найти вызовы `swift_getAssociatedTypeWitness` из настоящих кадров SwiftUI**
   (imageIndex 68 в crash-репорте) и выписать, какие associated type'ы
   отсутствуют.
3. **Реализовать недостающие SwiftUI-конформансы/witness tables** в карриере
   (`tools/research/ordinal-patch-probe/swiftui-extras/`), начиная с тех, что
   вызываются из выживших кадров SwiftUI. 627 экспортов `swiftui-stubs.txt` —
   в основном требования протоколов и witness tables, а не доступ-метадата.
4. **Убрать дубли классов** (benign, но должно быть чисто):
   `_TtCs20__StaticArrayStorage` (libCore.dylib vs libOmniKitStaticArrays.dylib),
   `ObservationRegistrar.ValueObservationStorage` (obs-real.dylib vs ...).
   Либо не вставлять пакетированные адаптеры, либо убрать дубли из карриеров.
5. После каждого изменения — пересобрать карриер, залить в `/var/jb/tmp/np/`,
   перезапустить цепочку, записать `.forced-by-frida` отчёт в `docs/research/device/`.

## Полезные артефакты

- `docs/research/device/claude-swiftui-extras-2026-12-20.md` — предыдущий разбор.
- `docs/research/device/claude-lazy-state-carrier-2026-12-20.md` — как собран
  текущий `libSwiftUIc.dylib`.
- `tools/research/ordinal-patch-probe/swiftui-extras/build-carrier.sh` — сборка
  карриера (`--push`).
- На устройстве: `/var/jb/tmp/np/libSwiftUIc.dylib.bak-frida` — исходный
  карриер (md5 `0832a7aefa7eb9320bdabbf87d56a3f1`), можно пересобрать через
  `auto-carriers.py build /System/Library/Frameworks/SwiftUI.framework/SwiftUI`.
- `/var/containers` и `/var/jb/Library` не модифицировались.
