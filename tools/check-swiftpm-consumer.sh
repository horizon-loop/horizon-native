#!/usr/bin/env bash
# A SwiftPM app that uses only HorizonMobile (swift-tools 5.9, no traits) resolves and builds this package with the
# Swift in PATH, and never fetches openui: its manifest needs Swift 6.4, and the package trait `OpenUI` (off by
# default) is the only thing that pulls it in. Run with Swift < 6.4 to prove that consumers on Xcode before 27 keep
# working.
#
#     tools/check-swiftpm-consumer.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/horizon-consumer.XXXXXX")"
# SwiftPM leaves its lock files next to the scratch directory, named after its path.
trap 'rm -rf "$scratch"; rm -f "$(dirname "$scratch")"/*"$(basename "$scratch")"*.lock' EXIT

mkdir -p "$scratch/Sources/Consumer"
cat > "$scratch/Package.swift" <<EOF
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Consumer",
    platforms: [.iOS(.v17), .macOS(.v14)],
    dependencies: [.package(path: "$root")],
    targets: [.target(name: "Consumer", dependencies: [.product(name: "HorizonMobile", package: "$(basename "$root")")])]
)
EOF
cat > "$scratch/Sources/Consumer/Consumer.swift" <<'EOF'
import HorizonMobile
EOF

swift --version 2>&1 | head -n 1
(cd "$scratch" && swift build)
if [ -e "$scratch/.build/checkouts/openui" ] || grep -q '"identity" : "openui"' "$scratch/Package.resolved" 2>/dev/null; then
    echo "check-swiftpm-consumer: the consumer fetched openui; it must only come with the OpenUI trait" >&2
    exit 1
fi
echo "check-swiftpm-consumer: a HorizonMobile-only consumer resolves and builds without openui"
