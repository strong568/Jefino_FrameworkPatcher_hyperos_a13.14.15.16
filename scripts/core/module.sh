#!/usr/bin/env bash
# scripts/core/module.sh
# Module creation functions

# Source dependencies
SCRIPT_CORE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/core/version.sh
if [ -z "${PATCH_ENGINE_VERSION:-}" ]; then
    source "$SCRIPT_CORE_DIR/version.sh"
fi
# shellcheck source=scripts/core/manifest.sh
source "$SCRIPT_CORE_DIR/manifest.sh"

create_module() {
    local api_level="$1"
    local device_name="$2"
    local version_name="$3"
    local kaorios_enabled="${4:-0}"
    # New metadata parameters for manifest generation
    local android_version="${5:-}"
    local features_csv="${6:-}"
    local workflow_run_id="${7:-local}"
    local workflow_url="${8:-}"
    local release_url="${9:-}"

    log "Creating module using FrameworkPatcherModule for $device_name (v$version_name)"

    local build_dir="build_module"
    rm -rf "$build_dir"

    # Copy FrameworkPatcherModule template
    cp -r "templates/framework-patcher-module" "$build_dir" || {
        err "FrameworkPatcherModule template not found: templates/framework-patcher-module"
        return 1
    }

    # Clean up unnecessary files from FrameworkPatcherModule template
    rm -f "$build_dir/.git" "$build_dir/.gitignore" "$build_dir/.gitattributes"
    rm -f "$build_dir/README.md" "$build_dir/changelog.md" "$build_dir/LICENSE"
    rm -f "$build_dir/update.json" "$build_dir/install.zip"
    rm -rf "$build_dir/common/addon" "$build_dir/zygisk"
    rm -f "$build_dir/system/placeholder" "$build_dir/common/addon/placeholder" "$build_dir/zygisk/placeholder"

    # Update module.prop for universal compatibility
    local module_prop="$build_dir/module.prop"
    if [ -f "$module_prop" ]; then
        # Update basic properties
        sed -i "s/^id=.*/id=mod_frameworks/" "$module_prop"
        sed -i "s/^name=.*/name=Framework Patch V2/" "$module_prop"
        sed -i "s/^version=.*/version=$version_name/" "$module_prop"
        sed -i "s/^versionCode=.*/versionCode=$version_name/" "$module_prop"
        sed -i "s/^author=.*/author=Jᴇғɪɴᴏ ⚝/" "$module_prop"
        sed -i "s/^description=.*/description=Framework patcher compatible with Magisk, KernelSU (KSU), and SUFS. Patched using frameworksforge.github.io\/FrameworkPatcher/" "$module_prop"
        if [[ "$api_level" =~ ^[0-9]+$ ]]; then
            sed -i "s/^minApi=.*/minApi=$api_level/" "$module_prop"
            sed -i "s/^maxApi=.*/maxApi=$api_level/" "$module_prop"
        fi

        # Remove updateJson line
        sed -i "/^updateJson=/d" "$module_prop"

        # Note: compatibility properties (minMagisk, ksu, etc.) are already in the template.
        # Do NOT append them again — this previously caused duplication.
    fi

    # Update customize.sh with framework replacements
    local customize_sh="$build_dir/customize.sh"
    if [ -f "$customize_sh" ]; then
        # Construct dynamic REPLACE list
        local replace_list=""
        
        # Create required directories and copy patched files
        mkdir -p "$build_dir/system/framework"
        mkdir -p "$build_dir/system/system_ext/framework"

        # copy patched files (if present in cwd) and add to REPLACE list
        if [ -f "framework_patched.jar" ]; then
            cp "framework_patched.jar" "$build_dir/system/framework/framework.jar"
            replace_list="${replace_list}/system/framework/framework.jar\n"
        fi
        
        if [ -f "services_patched.jar" ]; then
            cp "services_patched.jar" "$build_dir/system/framework/services.jar"
            replace_list="${replace_list}/system/framework/services.jar\n"
        fi
        
        if [ -f "miui-services_patched.jar" ]; then
            cp "miui-services_patched.jar" "$build_dir/system/system_ext/framework/miui-services.jar"
            replace_list="${replace_list}/system/system_ext/framework/miui-services.jar\n"
        fi

        if [ -f "miui-framework_patched.jar" ]; then
            cp "miui-framework_patched.jar" "$build_dir/system/system_ext/framework/miui-framework.jar"
            replace_list="${replace_list}/system/system_ext/framework/miui-framework.jar\n"
        fi

        # Replace the empty REPLACE section with our dynamic list
        # We use a temporary file to avoid complex sed escaping issues with newlines
        awk -v r="$replace_list" '{
            if ($0 ~ /^REPLACE="/) {
                print "REPLACE=\""
                printf "%s", r
                print "\""
                # Skip lines until the closing quote
                while (getline > 0 && $0 !~ /^"/) {}
            } else {
                print
            }
        }' "$customize_sh" > "${customize_sh}.tmp" && mv "${customize_sh}.tmp" "$customize_sh"
    fi

    # Copy Kaorios Toolbox files if present (1 / 1.0.9 = legacy, 2 / 2.0.6.4 = 2.0.6.4+)
    if [ "$kaorios_enabled" = "2" ] || [ "$kaorios_enabled" = "2.0.6.4" ]; then
        local k2_payload="${WORK_DIR:-.}/kaorios_2064_payload"
        if [ -d "$k2_payload" ]; then
            log "Including KaoriosToolbox 2.0.6.4 components in module"

            # 1. Native 4-ABI libkaoripif.so (arm64/arm32 in system/lib*, x86_64/x86 in kaoripif/*)
            if [ -f "$k2_payload/system/lib64/libkaoripif.so" ]; then
                mkdir -p "$build_dir/system/lib64"
                cp "$k2_payload/system/lib64/libkaoripif.so" "$build_dir/system/lib64/libkaoripif.so"
            fi
            if [ -f "$k2_payload/system/lib/libkaoripif.so" ]; then
                mkdir -p "$build_dir/system/lib"
                cp "$k2_payload/system/lib/libkaoripif.so" "$build_dir/system/lib/libkaoripif.so"
            fi
            if [ -d "$k2_payload/kaoripif" ]; then
                cp -r "$k2_payload/kaoripif" "$build_dir/kaoripif"
            fi

            # 2. SEPolicy rules, permissions XML, action.sh, post-fs-data.sh
            local k2_tpl="$k2_payload/module-template"
            if [ -f "$k2_tpl/sepolicy.rule" ]; then
                cp "$k2_tpl/sepolicy.rule" "$build_dir/sepolicy.rule"
            fi
            if [ -f "$k2_tpl/system/etc/permissions/com.kousei.kaorios.xml" ]; then
                mkdir -p "$build_dir/system/etc/permissions"
                cp "$k2_tpl/system/etc/permissions/com.kousei.kaorios.xml" "$build_dir/system/etc/permissions/com.kousei.kaorios.xml"
            fi
            if [ -f "$k2_tpl/action.sh" ]; then
                cp "$k2_tpl/action.sh" "$build_dir/action.sh"
                chmod +x "$build_dir/action.sh"
            fi
            if [ -f "$k2_tpl/post-fs-data.sh" ]; then
                cp "$k2_tpl/post-fs-data.sh" "$build_dir/post-fs-data.sh"
                chmod +x "$build_dir/post-fs-data.sh"
            fi

            # 3. Boot-completed service.sh (resetprop verifiedboot/lockstate + APK install update)
            if [ -f "$k2_tpl/service.sh" ]; then
                cp "$k2_tpl/service.sh" "$build_dir/service.sh"
                cat >> "$build_dir/service.sh" <<'EOF'

if [ -f "${MODDIR:-${0%/*}}/system/priv-app/KaoriosToolbox/KaoriosToolbox.apk" ]; then
    pm install -r "${MODDIR:-${0%/*}}/system/priv-app/KaoriosToolbox/KaoriosToolbox.apk" >/dev/null 2>&1 || true
fi
EOF
                chmod +x "$build_dir/service.sh"
            fi

            # 4. Optional KaoriosToolbox 2.0.6.4 APK as priv-app
            if [ -f "$k2_payload/KaoriosToolbox.apk" ]; then
                mkdir -p "$build_dir/system/priv-app/KaoriosToolbox"
                cp "$k2_payload/KaoriosToolbox.apk" "$build_dir/system/priv-app/KaoriosToolbox/KaoriosToolbox.apk"
                log "  • Bundled KaoriosToolbox 2.0.6.4 APK into system/priv-app/KaoriosToolbox/"
            fi

            # 5. Extend customize.sh with 4-ABI libkaoripif.so selection, permissions, SELinux labels & ART cache cleanup
            if [ -f "$customize_sh" ]; then
                cat >> "$customize_sh" <<'EOF'

# --- KaoriosToolbox 2.0.6.4 post-install setup ---
TARGET_ARCH="${ARCH:-}"
if [ -z "$TARGET_ARCH" ]; then
  case "$(uname -m 2>/dev/null)" in
    x86_64|amd64) TARGET_ARCH="x64" ;;
    i?86|x86) TARGET_ARCH="x86" ;;
    aarch64|arm64) TARGET_ARCH="arm64" ;;
    arm*) TARGET_ARCH="arm" ;;
  esac
fi

case "$TARGET_ARCH" in
  x64|x86_64)
    if [ -f "$MODPATH/kaoripif/x86_64/libkaoripif.so" ]; then
      mkdir -p "$MODPATH/system/lib64"
      mv -f "$MODPATH/kaoripif/x86_64/libkaoripif.so" "$MODPATH/system/lib64/libkaoripif.so"
    fi
    if [ -f "$MODPATH/kaoripif/x86/libkaoripif.so" ]; then
      mkdir -p "$MODPATH/system/lib"
      mv -f "$MODPATH/kaoripif/x86/libkaoripif.so" "$MODPATH/system/lib/libkaoripif.so"
    fi
    ;;
  x86|i?86)
    rm -f "$MODPATH/system/lib64/libkaoripif.so"
    if [ -f "$MODPATH/kaoripif/x86/libkaoripif.so" ]; then
      mkdir -p "$MODPATH/system/lib"
      mv -f "$MODPATH/kaoripif/x86/libkaoripif.so" "$MODPATH/system/lib/libkaoripif.so"
    fi
    ;;
  arm)
    rm -f "$MODPATH/system/lib64/libkaoripif.so"
    ;;
esac
rm -rf "$MODPATH/kaoripif"

for _kdir in "$MODPATH/system/lib64" "$MODPATH/system/lib" "$MODPATH/system/etc/permissions" "$MODPATH/system/priv-app"; do
  if [ -d "$_kdir" ]; then
    set_perm_recursive "$_kdir" 0 0 0755 0644 u:object_r:system_file:s0
  fi
done

rm -f /data/data/com.google.android.gms/cache/pif.prop /data/data/com.google.android.gms/pif.prop \
      /data/data/com.google.android.gms/cache/pif.json /data/data/com.google.android.gms/pif.json
rm -rf /data/system/package_cache/*
rm -rf /data/dalvik-cache/arm64/system@framework@* /data/dalvik-cache/arm64/system_ext@framework@*
rm -rf /data/dalvik-cache/arm/system@framework@* /data/dalvik-cache/arm/system_ext@framework@*
rm -rf /data/misc/apexdata/com.android.art/dalvik-cache/arm64/system@framework@* /data/misc/apexdata/com.android.art/dalvik-cache/arm64/system_ext@framework@*
rm -rf /data/misc/apexdata/com.android.art/dalvik-cache/arm/system@framework@* /data/misc/apexdata/com.android.art/dalvik-cache/arm/system_ext@framework@*
EOF
            fi

            if [ -f "$k2_payload/version.txt" ]; then
                local k2_ver
                k2_ver=$(cat "$k2_payload/version.txt")
                log "  • Kaorios 2.0.6.4 Payload: $k2_ver"
            fi
            log "✓ KaoriosToolbox 2.0.6.4 files added to module"
        else
            warn "Kaorios 2.0.6.4 payload directory not found at $k2_payload"
        fi
    elif { [ "$kaorios_enabled" = "1" ] || [ "$kaorios_enabled" = "1.0.9" ]; } && [ -d "kaorios_toolbox" ]; then
        log "Including Kaorios Toolbox 1.0.9 (legacy) components in module"
        
        # 1. Install APK as system app (priv-app)
        if [ -f "kaorios_toolbox/KaoriosToolbox.apk" ]; then
            mkdir -p "$build_dir/system/priv-app/KaoriosToolbox"
            cp "kaorios_toolbox/KaoriosToolbox.apk" "$build_dir/system/priv-app/KaoriosToolbox/KaoriosToolbox.apk"
            
            # Extract native libraries
            log "  • Extracting native libraries from APK..."
            mkdir -p "$build_dir/system/priv-app/KaoriosToolbox/lib"
            # Extract lib/arm64-v8a or lib/armeabi-v7a to lib/
            unzip -q "kaorios_toolbox/KaoriosToolbox.apk" "lib/*" -d "$build_dir/system/priv-app/KaoriosToolbox/" || true
        fi

        # 2. Install permissions
        if [ -f "kaorios_toolbox/privapp_whitelist_com.kousei.kaorios.xml" ]; then
            mkdir -p "$build_dir/system/etc/permissions"
            cp "kaorios_toolbox/privapp_whitelist_com.kousei.kaorios.xml" "$build_dir/system/etc/permissions/"
        fi
        
        # 3. Configure system properties
        {
            echo ""
            echo "# Kaorios Toolbox"
            echo "persist.sys.kaorios=kousei"
            echo "ro.control_privapp_permissions="
        } >> "$build_dir/system.prop"

        # 4. Add service script for user app update
        # service.sh is already in the template, but we ensure it's executable
        if [ -f "$build_dir/service.sh" ]; then
            chmod +x "$build_dir/service.sh"
        fi
        
        # Version info for tracking (optional, maybe in module.prop description or just log)
        if [ -f "kaorios_toolbox/version.txt" ]; then
             local k_ver=$(cat "kaorios_toolbox/version.txt")
             log "  • Kaorios Version: $k_ver"
        fi
        
        log "✓ Kaorios Toolbox 1.0.9 files added to module"
    fi

    # Generate build manifest
    generate_manifest "$device_name" "$version_name" "${android_version:-unknown}" "${api_level:-unknown}" "$features_csv" "$workflow_run_id" "$workflow_url" "$release_url"

    # Embed manifest in module ZIP
    local manifest_src="${WORK_DIR:-.}/build-manifest.json"
    if [ -f "$manifest_src" ]; then
        mkdir -p "$build_dir/META-INF"
        cp "$manifest_src" "$build_dir/META-INF/build-manifest.json"
        log "Embedded build manifest in module"
    fi

    local safe_version
    safe_version=$(printf "%s" "$version_name" | sed 's/[. ]/-/g')
    local zip_name="Framework-Patcher-${device_name}-${safe_version}.zip"

    if command -v 7z >/dev/null 2>&1; then
        (cd "$build_dir" && 7z a -tzip "../$zip_name" "*" >/dev/null) || {
            err "7z failed to create $zip_name"
            return 1
        }
    elif command -v zip >/dev/null 2>&1; then
        (cd "$build_dir" && zip -r "../$zip_name" . >/dev/null) || {
            err "zip failed to create $zip_name"
            return 1
        }
    else
        err "No archiver found (7z or zip). Install one to create module archive."
        return 1
    fi

    # Update manifest with final ZIP checksum
    update_manifest_with_zip_checksum "$zip_name"

    log "Created module: $zip_name"
    echo "$zip_name"
}

# Legacy function for backward compatibility
create_magisk_module() {
    create_module "$1" "$2" "$3" "magisk"
}
