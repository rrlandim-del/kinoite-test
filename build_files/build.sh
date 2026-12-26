#!/bin/bash

set -ouex pipefail

# Copy the contents of system_files/ of the git repo to /
cp -avf "/ctx/system_files"/. /

### Install packages

# Packages can be installed from any enabled yum repo on the image.
# RPMfusion repos are available by default in ublue main images
# List of rpmfusion packages can be found here:
# https://mirrors.rpmfusion.org/mirrorlist?path=free/fedora/updates/43/x86_64/repoview/index.html&protocol=https&redirect=1
dnf5 install -y /tmp/zfs-rpms/zfs-*.rpm /tmp/zfs-rpms/kmod-zfs-*.rpm /tmp/zfs-rpms/lib*.rpm
# Rebuild module dependencies and initramfs for the installed kernel
KERNEL_VERSION=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel | head -n 1)
dkms autoinstall -k "${KERNEL_VERSION}"
depmod -a "${KERNEL_VERSION}"


# this installs a package from fedora repos
dnf5 install -y rclone yad inotify-tools

# Use a COPR Example:
#
# dnf5 -y copr enable ublue-os/staging
# dnf5 -y install package
# Disable COPRs so they don't end up enabled on the final image:
# dnf5 -y copr disable ublue-os/staging

#### Example for enabling a System Unit File

systemctl enable podman.socket
