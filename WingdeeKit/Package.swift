// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WingdeeKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "WingdeeKit", targets: ["WingdeeKit"])],
    targets: [
        .target(name: "WingdeeKit"),
        .testTarget(name: "WingdeeKitTests", dependencies: ["WingdeeKit"]),
    ],
    swiftLanguageModes: [.v5]
)
