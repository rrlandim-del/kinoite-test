#!/usr/bin/env bash
set -euo pipefail

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

SPEC_FILE="$WORKDIR/texlive-dummy.spec"

echo "Querying repository for TeX Live packages and virtual provides..."

# Gather all texlive-* package names and tex(...) virtual capabilities
PROVIDES_LIST=$(
  {
    dnf repoquery --qf '%{name}' 'texlive-*' 2>/dev/null || true
    dnf repoquery --provides 'texlive-*' 2>/dev/null | grep -E '^tex\(' | sed 's/ =.*//' || true
  } | sort -u | grep -v '^texlive-dummy$'
)

# Generate the RPM .spec file
cat << 'EOF' > "$SPEC_FILE"
Name:           texlive-dummy
Version:        2026.1
Release:        1%{?dist}
Summary:        Dummy package to satisfy TeX Live dependencies for upstream CTAN installs
License:        MIT
BuildArch:      noarch

# Common binary paths required by some RPMs
Provides:       /usr/bin/tex
Provides:       /usr/bin/pdftex
Provides:       /usr/bin/pdflatex
Provides:       /usr/bin/lualatex
Provides:       /usr/bin/xelatex
Provides:       /usr/bin/bibtex
Provides:       /usr/bin/mktexlsr
Provides:       /usr/bin/fmtutil
Provides:       /usr/bin/texhash
Provides:       /usr/bin/updmap-sys
EOF

# Append every discovered package and tex(...) capability as a Provides
for item in $PROVIDES_LIST; do
    echo "Provides:       $item" >> "$SPEC_FILE"
done

cat << 'EOF' >> "$SPEC_FILE"

%description
Empty dummy RPM that satisfies Fedora TeX Live dependencies so upstream
CTAN TeX Live installations can be used without pulling in distro RPMs.

%prep
# Nothing to prepare

%build
# Nothing to build

%install
# Nothing to install

%files
# Empty payload

%changelog
* Wed Dec 30 2026 Builder <builder@localhost> - 2026.1-1
- Generated texlive-dummy RPM
EOF

echo "Building RPM..."
rpmbuild --define "_topdir $WORKDIR/rpmbuild" -bb "$SPEC_FILE"

OUTPUT_RPM=$(find "$WORKDIR/rpmbuild/RPMS" -name "*.rpm" | head -n 1)
cp "$OUTPUT_RPM" ./
echo "Created: $(basename "$OUTPUT_RPM")"
