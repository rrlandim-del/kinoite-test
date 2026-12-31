# Allow build scripts to be referenced without being copied into the final image
#FROM scratch AS ctx
#COPY build_files /
#COPY system_files /system_files

# Base Image
ARG BASE_IMAGE=quay.io/fedora-ostree-desktops/kinoite:45
## Other possible base images include:
# FROM ghcr.io/ublue-os/bazzite:testing
# FROM ghcr.io/ublue-os/aurora:stable
# FROM ghcr.io/ublue-os/bluefin-nvidia-open:stable
# 
# ... and so on, here are more base images
# Universal Blue Images: https://github.com/orgs/ublue-os/packages
# Fedora base image: quay.io/fedora/fedora-bootc:44
# CentOS base images: quay.io/centos-bootc/centos-bootc:stream10

### [IM]MUTABLE /opt
## Some bootable images, like Fedora, have /opt symlinked to /var/opt, in order to
## make it mutable/writable for users. However, some packages write files to this directory,
## thus its contents might be wiped out when bootc deploys an image, making it troublesome for
## some packages. Eg, google-chrome, docker-desktop.
##
## Uncomment the following line if one desires to make /opt immutable and be able to be used
## by the package manager.

# RUN rm /opt && mkdir /opt

### MODIFICATIONS
## make modifications desired in your image and install packages by modifying the build.sh script
## the following RUN directive does all the things required to run "build.sh" as recommended.
# --- Stage 1: Build the texlive-dummy RPM ---
FROM quay.io/fedora-ostree-desktops/kinoite:45 AS texlive-dummy-builder

COPY build-texlive-dummy.sh /tmp/build-texlive-dummy.sh

RUN dnf install -y rpm-build dnf5-plugins && \
    chmod +x /tmp/build-texlive-dummy.sh && \
    cd /tmp && \
    ./build-texlive-dummy.sh && \
    mkdir -p /texlive && \
    cp /tmp/texlive-dummy-*.noarch.rpm /texlive/

# --- Stage 2: Final Image ---
FROM quay.io/fedora-ostree-desktops/kinoite:45

# Install texlive-dummy first so subsequent packages (e.g., Kile) don't pull distro TeX Live
RUN --mount=type=bind,from=texlive-dummy-builder,source=/texlive,target=/tmp/texlive \
dnf install -y /tmp/texlive/texlive-dummy-*.noarch.rpm && \
dnf install -y --setopt=install_weak_deps=False kile okular && \
rm -f /tmp/texlive-dummy-*.noarch.rpm && \
dnf clean all


#RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
#dnf5 install -y  \
  #    /ctx/texlive*.rpm \
  #    kile okular dkms
FROM ${BASE_IMAGE} AS zfs-builder
RUN KERNEL_VERSION=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel | head -n 1) && \
dnf install -y \
      git gcc make autoconf automake libtool rpm-build kernel-rpm-macros \
      kernel-devel-${KERNEL_VERSION} elfutils-libelf-devel zlib-devel \
      libuuid-devel libblkid-devel openssl-devel libtirpc-devel \
      libaio-devel libattr-devel libudev-devel python3-devel \
      python3-setuptools python3-cffi python3-packaging libffi-devel ncompress && \
    git clone  https://github.com/openzfs/zfs.git /tmp/zfs && \
    cd /tmp/zfs && \
    ./autogen.sh && \
    ./configure --with-linux=/usr/src/kernels/${KERNEL_VERSION} && \
    make -j$(nproc) rpm && \
    mkdir -p /rpms && \
    cp /tmp/zfs/*.rpm /rpms/ && \
    rm -f /rpms/*.src.rpm /rpms/*debug*.rpm /rpms/zfs-test-*.rpm

#FROM scratch
#COPY build_files/build.sh build_files/texlive*.rpm /rpms/
FROM quay.io/fedora-ostree-desktops/kinoite:45
RUN --mount=type=bind,from=zfs-builder,source=/rpms,target=/tmp/zfs-rpms \
dnf5 install -y --nogpgcheck /tmp/zfs-rpms/*.rpm
RUN --mount=type=secret,id=mok_priv,target=/tmp/mok.priv \
--mount=type=secret,id=mok_pem,target=/tmp/mok.pem \
KERNEL_VERSION=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel | head -n 1) && \
ZFS_VERSION=$(rpm -q --qf '%{VERSION}\n' zfs-dkms) && \
mkdir -p /etc/dkms && \
printf "mok_signing_key=/tmp/mok.priv\nmok_certificate=/tmp/mok.pem\n" > /etc/dkms/framework.conf && \
dkms install -m zfs -v "${ZFS_VERSION}" -k "${KERNEL_VERSION}" --force && \
rm -f /etc/dkms/framework.conf && \
depmod -a "${KERNEL_VERSION}" 
RUN KERNEL_VERSION=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel-core) && \
    dracut --no-hostonly --kver "${KERNEL_VERSION}" --reproducible -v --add ostree -f "/lib/modules/${KERNEL_VERSION}/initramfs.img"

# this installs a package from fedora repos
RUN dnf5 install -y rclone  inotify-tools python3-pyqt6


RUN dnf5 clean all && \
    rm -rf /run/dnf /var/lib/dnf/repos /var/lib/rpm-state /run/selinux-policy /var/lib/pcp /tmp/* \
    /var/cache/* /var/log/* /var/lib/dnf/*

### LINTING
## Verify final image and contents are correct.
RUN bootc container lint
