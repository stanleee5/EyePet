#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Command Line Tools만 설치된 환경에서도 Swift Testing 프레임워크를 찾는다.
developer_dir="${DEVELOPER_DIR:-$(xcode-select -p)}"
frameworks="$developer_dir/Library/Developer/Frameworks"
options=()
if [[ -d "$frameworks/Testing.framework" ]]; then
    options+=(
        -Xswiftc -F -Xswiftc "$frameworks"
        -Xlinker -F -Xlinker "$frameworks"
        -Xlinker -rpath -Xlinker "$frameworks"
        -Xlinker -rpath -Xlinker "$developer_dir/Library/Developer/usr/lib"
    )
    plugins="$developer_dir/usr/lib/swift/host/plugins/testing"
    if [[ -d "$plugins" ]]; then
        options+=(-Xswiftc -plugin-path -Xswiftc "$plugins")
    fi
fi

swift test --disable-xctest "${options[@]}" "$@"
