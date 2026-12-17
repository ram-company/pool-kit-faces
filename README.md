# PoolKitFaces

Desert Ant Labs' [Face](https://github.com/Desert-Ant-Labs/desert-ant-core) behind PoolKit's face protocols: `Face` finds the faces and gives each a faceprint (`FaceReading`), and its `FaceLibrary` groups them into people (`FaceGrouper`). Names and corrections stay in PoolKit's record of people.

Add it beside PoolKit, pinned as PoolKit is:

```swift
.package(url: "https://github.com/ram-company/pool-kit-faces", .upToNextMinor(from: "0.7.0"))
```

```swift
import DesertAnt
import PoolKit
import PoolKitFaces

// Production apps configure a Desert Ant API key at launch (platform.desertant.com).
// Leave it out while building and testing locally.
if let apiKey = Bundle.main.object(forInfoDictionaryKey: "DAL_API_KEY") as? String, !apiKey.isEmpty {
    DesertAnt.configure(apiKey: apiKey)
}

var config = PoolConfig.standard(directory: directory)
config.faces = .desertAnt(directory: directory)
// Optional: keep `index()` from reading faces right away so you can call `readFaces()` separately.
// config.indexOptions.readsFaces = false
try await FaceSetup.downloadDesertAnt(into: directory)   // about 26 MB, once
let photos = PhotoIndex(config: config)
try await photos.readFaces()
```

> **Debug builds are 10x+ slower.** Face reading and grouping run unoptimized Swift in Debug (`-Onone`), which makes face passes look much slower than they are. Measure face speed in a Release build (`-O`).

### Production API key

Face runs without an API key while you build and test locally. Before shipping to production, create a key at [platform.desertant.com](https://platform.desertant.com) and call `DesertAnt.configure(apiKey:)` at launch before the first `readFaces()` or `index()` (see Desert Ant's [SDK setup guide](https://github.com/Desert-Ant-Labs/desert-ant-core/blob/main/docs/setup.md) and [attribution guide](https://license.desertant.com/attribution)).

To read faces with it in the `pool` command-line tool, build `pool-faces-desertant`, a program that speaks `pool`'s `pool-faces/1` protocol, and name it in `pool`'s settings file. The released `pool` runs it; no copy of `pool` is built with it.

```bash
swift build -c release --product pool-faces-desertant
cp .build/release/pool-faces-desertant /usr/local/bin/
```

```json
{ "faceModels": [{ "id": "desertant", "command": "/usr/local/bin/pool-faces-desertant" }] }
```

```bash
pool people models install desertant --accept-license
pool index --people --face-model desertant
```

The install downloads the model into a folder `pool` gives it; `--accept-license` says you accept the Desert Ant Labs Source-Available License. The program sees every photo `pool` reads faces in. `pool`'s `.docs/people.md` describes the protocol.

`docs/recipe.mdx` is the page for the docs site: what the app accepts with the model's licence, what the library sends, and how a wake treats it.

## Build

`swift build` and `swift test` need nothing set: the package takes PoolKit from [ram-company/pool-kit](https://github.com/ram-company/pool-kit), at any 0.7 release from the one `Package.swift` names, 0.7.0. To build against a checkout of PoolKit instead, name its folder in `POOL_KIT_PATH`:

```bash
POOL_KIT_PATH=/path/to/pool-kit swift test
```

Tests never download the model: a made-up reader stands in for `Face`, and the same people fixtures run with PoolKit's own grouping and with `FaceLibrary`.

## Licence

PoolKitFaces comes under PoolKit's licence, [LICENSE.md](LICENSE.md). Face keeps its own, the Desert Ant Labs Source-Available License at [license.desertant.com](https://license.desertant.com); [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) lists what this package builds against.
