#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
# 仅替换系统框架导入；其余安装器代码与生产源码一致。
sed 's/^import InputMethodKit$/import CoreFoundation/' "$repo_dir/sources/InputSource.swift" > "$test_dir/InputSource.swift"
swiftc -module-cache-path "$test_dir/module-cache" "$test_dir/InputSource.swift" "$repo_dir/tests/InputSourceTests.swift" -o "$test_dir/installer-tests"
"$test_dir/installer-tests"

# 在隔离的安装目标中验证 postinstall：启用失败必须停止，不能继续选择输入源。
mkdir -p "$test_dir/Squirrel.app/Contents/MacOS"
cat > "$test_dir/Squirrel.app/Contents/MacOS/Squirrel" <<'STUB'
#!/bin/bash
printf '%s\n' "$1" >> "$INSTALLER_TEST_LOG"
if [[ "$1" == --enable-input-source ]]; then exit 7; fi
STUB
chmod +x "$test_dir/Squirrel.app/Contents/MacOS/Squirrel"
sed -e 's@/usr/bin/stat -f%Su /dev/console@printf test@' \
    -e 's@/usr/bin/sudo -u "${login_user}" @@g' \
    -e 's@/usr/bin/killall Squirrel@true@' \
    "$repo_dir/scripts/postinstall" > "$test_dir/postinstall"
status=0
DSTROOT="$test_dir" RIME_NO_PREBUILD=1 INSTALLER_TEST_LOG="$test_dir/calls" \
    bash "$test_dir/postinstall" || status=$?
[[ "$status" == 7 ]]
! grep -q -- '--select-input-source' "$test_dir/calls"
printf '%s\n' 'PASS: postinstall propagates enable failure and skips selection'
