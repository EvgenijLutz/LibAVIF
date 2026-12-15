# LibAVIF

Precompiled [libavif](https://github.com/aomediacodec/libavif) for all Apple platforms with [dav1d](https://code.videolan.org/videolan/dav1d) decoder, [aom](https://aomedia.googlesource.com/aom/) encoder and [yuv](https://chromium.googlesource.com/libyuv/libyuv/) color correction. This package is mainly used by [ImageTools](https://github.com/EvgenijLutz/ImageTools), but you can use it as a standalone library, too.

## Getting started

### Prerequisites

- Swift version: Swift 6.4+
- macOS 12, iOS 15, tvOS 15, watchOS 9 or visionOS 1

### Adding as a dependency

Add the package to your Xcode project:
1. In Xcode, open **File -> Add Package Dependencies...**
2. Enter the package URL: 
```plain
https://github.com/EvgenijLutz/LibAVIF.git
```
3. Choose your dependency rule and you're good to go!

Alternatively, add the package as a dependency in your `Package.swift` file:
```swift
dependencies: [
    .package(url: "https://github.com/EvgenijLutz/LibAVIF.git", from: "1.4.2")
]
```

## Interface

Add the `libavif`, `dav1d`, `aom` and `libyuv` targets to your project and access the API in C or C++:

```c
#include <avif/avif.h>
```


## Future

The following features are planned for the future:

- Android, Windows and Linux support
- Swift helpers for avif import/export
