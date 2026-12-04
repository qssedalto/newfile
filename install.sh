#!/bin/bash
set -Eeuo pipefail

TEAM="9JH3YP75ZF"
GROUP="$TEAM.dev.newfile.NewFile"
DEST="/Volumes/Macintosh SSD/Applications/NewFile.app"
EXT_NAME="NewFileExtension.appex"
EXT_ID="dev.newfile.NewFile.NewFileExtension"
ROOT="$(cd "$(dirname "$0")" && pwd -P)"
DERIVED="$ROOT/Build"
PARENT="$(dirname "$DEST")"
STAGE=""
MOVED_OLD=0
MOVED_NEW=0
COMMITTED=0
PREVIOUS_RUNNING_APP=""
STOP_STARTED=0
EXTENSION_PAUSED=0

die() { printf '错误：%s\n' "$*" >&2; exit 1; }
cleanup() {
    local status=$?
    trap - EXIT
    if [[ "$COMMITTED" == 0 && "$MOVED_OLD" == 1 ]]; then
        if [[ "$MOVED_NEW" == 1 && -e "$DEST" ]]; then
            if ! mv "$DEST" "$STAGE/failed.app"; then
                printf '无法移走失败版本。旧版保留在：%s/previous.app\n' "$STAGE" >&2
                exit 1
            fi
        fi
        if ! mv "$STAGE/previous.app" "$DEST"; then
            printf '自动回滚失败。旧版保留在：%s/previous.app\n' "$STAGE" >&2
            exit 1
        fi
        /usr/bin/pluginkit -a "$DEST/Contents/PlugIns/$EXT_NAME" >/dev/null 2>&1 || true
        printf '已恢复旧版。\n' >&2
    elif [[ "$COMMITTED" == 0 && "$MOVED_NEW" == 1 ]]; then
        mv "$DEST" "$STAGE/failed.app" || exit 1
    fi
    if [[ -n "$STAGE" && -d "$STAGE" ]]; then
        if [[ -e "$STAGE/previous.app" ]]; then
            printf '旧版备份保留于：%s/previous.app\n' "$STAGE"
        else
            rm -rf -- "$STAGE"
        fi
    fi
    if [[ "$COMMITTED" == 0 && "$EXTENSION_PAUSED" == 1 && -d "$DEST/Contents/PlugIns/$EXT_NAME" ]]; then
        /usr/bin/pluginkit -a "$DEST/Contents/PlugIns/$EXT_NAME" >/dev/null 2>&1 || true
        /usr/bin/pluginkit -e use -i "$EXT_ID" >/dev/null 2>&1 || printf '请在系统设置中重新启用旧版 Finder 扩展。\n' >&2
        if [[ "${NEWFILE_RESTART_FINDER:-1}" == 1 ]]; then
            /usr/bin/killall Finder >/dev/null 2>&1 || true
        fi
    fi
    if [[ "$COMMITTED" == 0 && "$STOP_STARTED" == 1 && -n "$PREVIOUS_RUNNING_APP" && -d "$PREVIOUS_RUNNING_APP" ]]; then
        printf '尝试重新启动原版：%s\n' "$PREVIOUS_RUNNING_APP" >&2
        /usr/bin/open "$PREVIOUS_RUNNING_APP" || true
    fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'rc=$?; printf "安装脚本出错：第 %s 行，退出状态 %s\n" "$LINENO" "$rc" >&2' ERR

[[ "$(uname -s)" == Darwin ]] || die "必须在 macOS 上执行。"
[[ -d "$PARENT" && -w "$PARENT" ]] || die "外置 SSD 未挂载或安装目录不可写。"
[[ ! -L "$DEST" ]] || die "安装目标是符号链接，停止。"
[[ ! -e "$DEST" || -d "$DEST/Contents" ]] || die "目标不是有效的应用程序包。"
command -v xcodegen >/dev/null || die "请先运行 brew install xcodegen"
xcodebuild -version >/dev/null || die "请先配置完整 Xcode。"
cd "$ROOT"

# Match NewFile executables by their full bundle path, including copies
# launched from Xcode or installed elsewhere. Never terminate Finder itself.
processes() {
    /bin/ps -axww -o pid=,comm= | /usr/bin/awk '
        { pid=$1; sub(/^[[:space:]]*[0-9]+[[:space:]]+/, "") }
        /\/NewFile\.app\/Contents\/MacOS\/NewFile$/ ||
        /\/NewFile\.app\/Contents\/PlugIns\/NewFileExtension\.appex\/Contents\/MacOS\/NewFileExtension$/ {
            print pid
        }'
}

running_app() {
    /bin/ps -axww -o comm= | /usr/bin/awk '
        !found && /\/NewFile\.app\/Contents\/MacOS\/NewFile$/ {
            sub(/^[[:space:]]+/, "")
            sub(/\/Contents\/MacOS\/NewFile$/, "")
            path=$0
            found=1
        }
        END { if (found) print path }'
}

stop_newfile() {
    local pid remaining attempt
    # Stop the host first; the Finder extension may otherwise remain alive.
    for ((attempt=0; attempt<20; attempt++)); do
        remaining="$(processes)" || { printf "无法读取 NewFile 进程列表。\n" >&2; return 1; }
        [[ -n "$remaining" ]] || return 0
        while IFS= read -r pid; do
            [[ "$pid" =~ ^[0-9]+$ ]] || continue
            kill -TERM "$pid" 2>/dev/null || true
        done <<< "$remaining"
        sleep 0.5
    done
    remaining="$(processes)" || return 1
    [[ -z "$remaining" ]]
}

printf '\n===== 停止当前 NewFile =====\n'
PREVIOUS_RUNNING_APP="$(running_app)" || die "无法读取当前运行的 NewFile 路径。"
CURRENT_PROCESSES="$(processes)" || die "无法读取进程列表。"
# A Finder extension can be running even if the host window is closed.
if [[ -z "$PREVIOUS_RUNNING_APP" && -d "$DEST" && -n "$CURRENT_PROCESSES" ]]; then
    PREVIOUS_RUNNING_APP="$DEST"
fi
STOP_STARTED=1
# Stop Finder from repeatedly launching the extension while it is being replaced.
if [[ -d "$DEST/Contents/PlugIns/$EXT_NAME" ]]; then
    EXTENSION_PAUSED=1
    /usr/bin/pluginkit -e ignore -i "$EXT_ID" || die "无法暂停 NewFile Finder 扩展。"
fi
stop_newfile || die "NewFile 或 Finder 扩展仍在运行，请关闭后重试。"
printf '旧版进程已退出。\n'

printf '\n===== 生成 Xcode 工程 =====\n'
xcodegen generate
printf '\n===== 编译 Release =====\n'
xcodebuild -project NewFile.xcodeproj -scheme NewFile \
    -configuration Release -destination 'platform=macOS' \
    -derivedDataPath "$DERIVED" DEVELOPMENT_TEAM="$TEAM" \
    -allowProvisioningUpdates build

BUILT="$DERIVED/Build/Products/Release/NewFile.app"
verify() {
    local app="$1" target ent actual group
    [[ -d "$app/Contents/PlugIns/$EXT_NAME" ]] || return 1
    local helper="$app/Contents/Helpers/NewFileRenameHelper.app"
    [[ -d "$helper" ]] || return 1
    /usr/bin/codesign --verify --strict "$helper" || return 1
    actual="$(/usr/bin/codesign -dv --verbose=4 "$helper" 2>&1 | /usr/bin/sed -n 's/^TeamIdentifier=//p')"
    [[ "$actual" == "$TEAM" ]] || return 1
    /usr/bin/codesign --verify --deep --strict --verbose=2 "$app" || return 1
    for target in "$app" "$app/Contents/PlugIns/$EXT_NAME"; do
        /usr/bin/codesign --verify --strict "$target" || return 1
        actual="$(/usr/bin/codesign -dv --verbose=4 "$target" 2>&1 | /usr/bin/sed -n 's/^TeamIdentifier=//p')"
        [[ "$actual" == "$TEAM" ]] || { printf '签名团队不匹配：%s\n' "$target" >&2; return 1; }
        group="$(/usr/libexec/PlistBuddy -c 'Print :NewFileAppGroup' "$target/Contents/Info.plist")" || return 1
        [[ "$group" == "$GROUP" ]] || return 1
        ent="$(/usr/bin/codesign -d --entitlements :- "$target" 2>/dev/null)" || return 1
        printf '%s' "$ent" | /usr/bin/grep -Fq "<string>$GROUP</string>" || return 1
    done
}

printf '\n===== 验证编译产物 =====\n'
verify "$BUILT" || die "编译产物签名或 App Group 验证失败，未替换旧版。"

STAGE="$(mktemp -d "$PARENT/.NewFile-install.XXXXXXXX")"
printf '\n===== 暂存并验证 =====\n'
/usr/bin/ditto "$BUILT" "$STAGE/NewFile.app"
verify "$STAGE/NewFile.app" || die "暂存副本验证失败。"

printf '\n===== 确认旧版未重新启动 =====\n'
stop_newfile || die "检测到旧版仍在运行，未替换应用程序。"

printf '\n===== 同步到外置 SSD =====\n'
if [[ -e "$DEST" ]]; then
    /usr/bin/pluginkit -r "$DEST/Contents/PlugIns/$EXT_NAME" >/dev/null 2>&1 || true
    mv "$DEST" "$STAGE/previous.app"
    MOVED_OLD=1
fi
mv "$STAGE/NewFile.app" "$DEST"
MOVED_NEW=1
verify "$DEST" || die "安装后的签名验证失败。"
printf '\n===== 注册 Finder 扩展 =====\n'
# Remove registrations for this project's build and its installer backups,
# not their files. Leave unrelated applications and plugins untouched.
for duplicate in "$BUILT/Contents/PlugIns/$EXT_NAME" "$PARENT"/.NewFile-install.*/previous.app/Contents/PlugIns/"$EXT_NAME"; do
    if [[ -d "$duplicate" && ! -L "$duplicate" ]]; then
        /usr/bin/pluginkit -r "$duplicate" >/dev/null 2>&1 || true
    fi
done
/usr/bin/pluginkit -r "$DEST/Contents/PlugIns/$EXT_NAME" >/dev/null 2>&1 || true
/usr/bin/pluginkit -a "$DEST/Contents/PlugIns/$EXT_NAME" || die "扩展注册失败。"
/usr/bin/pluginkit -e use -i "$EXT_ID" || die "无法启用新版 Finder 扩展。"
COMMITTED=1

# Keep one installation's old app as a rollback copy; never delete user data.
printf '\n安装成功：%s\n' "$DEST"
printf 'Team ID：%s\nApp Group：%s\n' "$TEAM" "$GROUP"
/usr/bin/open -n "$DEST" || printf '请手动打开 NewFile。\n' >&2
printf '\n===== 检查扩展注册 =====\n'
/usr/bin/pluginkit -m -A -D -vv -i "$EXT_ID" || printf '无法读取扩展注册状态。\n' >&2
if [[ "${NEWFILE_RESTART_FINDER:-1}" == 1 ]]; then
    printf '\n===== 刷新 Finder =====\n'
    /usr/bin/killall Finder >/dev/null 2>&1 || true
    /usr/bin/open -a Finder || printf '请手动打开 Finder。\n' >&2
fi
printf '如仍显示“正在等待…”，请关闭菜单后再打开，并检查扩展注册及日志。\n'
