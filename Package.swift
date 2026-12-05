// swift-tools-version:6.2
import PackageDescription

// pl-apple-trans -- pure Apple capability library (machine translation + lemma/POS tagging).
// Author: dozr83 (https://github.com/dozr83)
// Contains only AppleTrans: no plcore linkage, no session state, no ASS assembly;
// data/rules/behavior matrix are accessed by the caller directly through plcore (in-process Rust calls).
// Swift -> Rust bindings and the old orchestration moved to PlayLang/Packages/PlcoreBridge (used only by PlayLang).
// Consumer: MePlayer (loads libAppleTrans.dylib dynamically).
let package = Package(
    name: "PlAppleTrans",
    platforms: [.macOS(.v26), .iOS(.v17)],
    products: [
        .library(name: "AppleTrans", type: .dynamic, targets: ["AppleTrans"]),
    ],
    targets: [
        // Narrow interface for Apple Translation + NLTagger only; no dependency on plcore
        .target(
            name: "AppleTrans",
            path: "Sources/AppleTrans"
        ),
    ]
)
