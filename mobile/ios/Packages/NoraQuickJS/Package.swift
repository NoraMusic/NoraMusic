// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "NoraQuickJS",
  platforms: [.iOS(.v18)],
  products: [.library(name: "NoraQuickJS", targets: ["NoraQuickJS"])],
  targets: [
    .target(
      name: "NoraQuickJS",
      publicHeadersPath: "include",
      cSettings: [
        .headerSearchPath("quickjs"),
        .define("_GNU_SOURCE"),
        .define("CONFIG_VERSION", to: "\"2026-06-04\""),
      ]
    )
  ]
)
