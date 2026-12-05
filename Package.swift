// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "FindMyThingsDeps",
    dependencies: [
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", .upToNextMajor(from: "10.23.0")),
        .package(url: "https://github.com/groue/GRDB.swift.git", .upToNextMajor(from: "6.27.0"))
    ]
)
