#!/usr/bin/env bash
set -e

# Group logging using the ::group:: workflow command
echo "::group::nanoda Output"
echo "Checking environment with nanoda external type checker"

# handle_exit function to capture exit status and cleanup
handle_exit() {
    exit_status=$?

    # Close the log group before cleanup
    echo "::endgroup::"

    # Always cleanup temporary files/directories
    echo "Cleaning up temporary files..."
    rm -rf _lean4export _nanoda_lib _nanoda_export.txt _nanoda_config.json

    if [ $exit_status -ne 0 ]; then
        echo "nanoda-status=FAILURE" >> "$GITHUB_OUTPUT"
        echo "::error::nanoda check failed"
    elif [ "${NANODA_UNSUPPORTED:-false}" = "true" ]; then
        # Nothing was checked, so `nanoda-status` stays empty, as when the step does not run.
        echo
    else
        echo "nanoda-status=SUCCESS" >> "$GITHUB_OUTPUT"
        echo
    fi
}
trap handle_exit EXIT

# Check for conflicting directories before we start
if [ -d "_lean4export" ] || [ -d "_nanoda_lib" ]; then
    echo "::error::Directories _lean4export or _nanoda_lib already exist. Please remove them before running nanoda."
    exit 1
fi

toolchain_version=$(< lean-toolchain cut -d: -f 2 | tr -d '[:space:]')
echo "Detected toolchain version: $toolchain_version"

# Since Lean v4.35.0 the toolchain ships the exporter as `leanexport`, and
# v4.35.0 to v4.37.x also ship `nanoda_bin`, built from the nanoda revision
# that matches the toolchain's kernel and export format.
LEANEXPORT_BIN="$(elan which leanexport 2>/dev/null || true)"
NANODA_BIN="$(elan which nanoda_bin 2>/dev/null || true)"
if [ ! -x "$LEANEXPORT_BIN" ]; then LEANEXPORT_BIN=""; fi
if [ ! -x "$NANODA_BIN" ]; then NANODA_BIN=""; fi

# Lean v4.38.0-rc1 and later no longer bundle nanoda (leanprover/lean4#16903),
# and no nanoda release supports their kernel or export format. `nanoda` is
# not supported there: warn and check nothing. These are the toolchains that
# ship `leanexport` but not `nanoda_bin`; detecting them by what they ship
# rather than by version also covers nightlies.
if [ -n "$LEANEXPORT_BIN" ] && [ -z "$NANODA_BIN" ]; then
    echo "::warning::\`nanoda: true\` is no longer supported on Lean v4.38.0 and later ($toolchain_version does not bundle nanoda, and no nanoda release supports its kernel), so nothing was checked. Change to \`lake-check: paranoid\`, which checks the project with every external checker the toolchain bundles; the lean-action README section \"Independent kernel checks with lake check\" describes the runner setup it needs. It has no equivalent of \`nanoda-allow-sorry: true\`: \`lake check\` permits only the standard axioms."
    NANODA_UNSUPPORTED=true
    exit 0
fi

# On older toolchains `nanoda` still runs, but is deprecated.
echo "::warning::\`nanoda\` is deprecated; use \`lake-check: paranoid\` instead (Lean v4.35.0-rc2 and later), which runs every external checker bundled with the toolchain. It has no equivalent of \`nanoda-allow-sorry: true\`, because \`lake check\` permits only the standard axioms, so projects that carry a \`sorry\` can stay on this input until they move to Lean v4.38.0."

# Step 1: Find or build the exporter
if [ -n "$LEANEXPORT_BIN" ]; then
    echo "Using bundled leanexport from the active Lean toolchain: $LEANEXPORT_BIN"
else
    echo "Bundled leanexport is unavailable for this toolchain; building leanprover/lean4export"
    git clone https://github.com/leanprover/lean4export.git _lean4export
    (
        cd _lean4export
        git config advice.detachedHead false
        # lean4export tags a revision for each toolchain it supports
        if git rev-parse --verify --quiet "refs/tags/$toolchain_version" > /dev/null; then
            git checkout "$toolchain_version"
        else
            echo "::warning::lean4export has no tag $toolchain_version; building its default branch"
        fi
        cp ../lean-toolchain .
        lake build
    )
    LEANEXPORT_BIN="$PWD/_lean4export/.lake/build/bin/lean4export"
fi

# Step 2: Find or build nanoda
if [ -n "$NANODA_BIN" ]; then
    echo "Using bundled nanoda_bin from the active Lean toolchain: $NANODA_BIN"
else
    echo "Bundled nanoda_bin is unavailable for this toolchain; building ammkrn/nanoda_lib"
    echo "Checking for Rust installation..."
    if ! command -v cargo &> /dev/null; then
        echo "Installing Rust toolchain..."
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable --profile minimal
        # shellcheck source=/dev/null
        source "$HOME/.cargo/env"
    else
        echo "Rust already installed: $(cargo --version)"
    fi
    # The default branch reads the NDJSON export format 3.1.x written by
    # lean4export for these toolchains.
    git clone --depth 1 https://github.com/ammkrn/nanoda_lib.git _nanoda_lib
    (
        cd _nanoda_lib
        cargo build --release
    )
    NANODA_BIN="$PWD/_nanoda_lib/target/release/nanoda_bin"
fi

# Step 3: Detect module name from lakefile
# The root module of the first `lean_lib` (by default its name), falling back to
# the package name.
echo "Detecting module name..."
MODULE_NAME=""

if [ -f "lakefile.toml" ]; then
    MODULE_NAME=$(grep -A5 '^\[\[lean_lib\]\]' lakefile.toml | grep -E '^name *=' | head -1 | sed 's/.*= *"\([^"]*\)".*/\1/' || true)
    if [ -z "$MODULE_NAME" ]; then
        # `name` at the top level or in a [package] section
        MODULE_NAME=$(sed -n '1,/^\[\[/p' lakefile.toml | grep -E '^name *=' | head -1 | sed 's/.*= *"\([^"]*\)".*/\1/' || true)
    fi
fi

if [ -z "$MODULE_NAME" ] && [ -f "lakefile.lean" ]; then
    MODULE_NAME=$(grep -E "^\s*lean_lib\s+" lakefile.lean | head -1 | awk '{print $2}' | tr -d '«»' || true)
    if [ -z "$MODULE_NAME" ]; then
        # Try to extract from 'package' declaration (allowing leading whitespace)
        MODULE_NAME=$(grep -E "^\s*package\s+" lakefile.lean | head -1 | awk '{print $2}' | tr -d '«»' || true)
    fi
fi

if [ -z "$MODULE_NAME" ]; then
    echo "::error::Could not detect module name from lakefile.toml or lakefile.lean"
    exit 1
fi

echo "Detected module name: $MODULE_NAME"

# Step 4: Export the project
echo "Exporting $MODULE_NAME..."
EXPORT_FILE="_nanoda_export.txt"
lake env "$LEANEXPORT_BIN" "$MODULE_NAME" > "$EXPORT_FILE"

echo "Export file size: $(wc -c < "$EXPORT_FILE") bytes"
echo "Export file lines: $(wc -l < "$EXPORT_FILE") lines"

# Step 5: Create nanoda config
echo "Creating nanoda configuration..."
CONFIG_FILE="_nanoda_config.json"

# Build permitted_axioms array
PERMITTED_AXIOMS='["propext", "Classical.choice", "Quot.sound", "Lean.trustCompiler"'
if [ "$NANODA_ALLOW_SORRY" = "true" ]; then
    PERMITTED_AXIOMS="$PERMITTED_AXIOMS, \"sorryAx\""
    echo "Note: sorryAx axiom is permitted"
fi
PERMITTED_AXIOMS="$PERMITTED_AXIOMS]"

cat > "$CONFIG_FILE" << EOF
{
    "export_file_path": "$EXPORT_FILE",
    "use_stdin": false,
    "permitted_axioms": $PERMITTED_AXIOMS,
    "unpermitted_axiom_hard_error": false,
    "nat_extension": true,
    "string_extension": true,
    "print_success_message": true
}
EOF

echo "Config file contents:"
cat "$CONFIG_FILE"

# Step 6: Run nanoda
echo ""
echo "Running nanoda type checker..."
"$NANODA_BIN" "$CONFIG_FILE"

echo "nanoda check completed successfully"
