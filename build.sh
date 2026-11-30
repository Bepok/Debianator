#!/bin/sh
# Build entry point. Every stage runs inside the pinned build container (container/Containerfile).
# Usage: ./build.sh uboot|kernel|initramfs|apps|rootfs|image|all
#        ./build.sh run <command> [args]     run any command in the container
# Env: ENGINE=docker|podman (default: whichever is installed, docker first).
set -eu
cd "$(dirname "$0")"

usage() { echo "usage: ./build.sh uboot|kernel|initramfs|apps|rootfs|image|all | run <command> [args]" >&2; exit 2; }
[ $# -gt 0 ] || usage

ENGINE=${ENGINE:-$(command -v docker || command -v podman)}
IMAGE=r36s-a33-ga36-build
case $(basename "$ENGINE") in podman) userns=--userns=keep-id ;; *) userns= ;; esac
if [ -t 0 ]; then it=-it; else it=; fi
mkdir -p out   # git-ignored, so absent in a fresh worktree; created here so the host user owns it

"$ENGINE" build -q -t "$IMAGE" -f container/Containerfile container >/dev/null

run() {
	"$ENGINE" run --rm $it $userns --user "$(id -u):$(id -g)" -e HOME=/tmp \
		-v "$PWD:/work" -w /work "$IMAGE" "$@"
}

# apps and rootfs run mmdebstrap --mode=root and chroot into armhf: root in a privileged container, armhf through the
# host's qemu-user-binfmt (binfmt_misc is not namespaced). Their scripts hand their output back to HOST_UID:HOST_GID.
root() {
	"$ENGINE" run --rm $it --privileged -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
		-v "$PWD:/work" -w /work "$IMAGE" "$@"
}

version() { git describe --tags --always --dirty 2>/dev/null || echo dev; }

stage=$1
shift
case $stage in
	uboot) run scripts/build-uboot.sh ;;
	kernel) run scripts/build-kernel.sh ;;
	initramfs) run scripts/make-test-initramfs.sh ;;
	apps) run scripts/fetch-apps.sh; run scripts/build-cross.sh; root scripts/build-apps.sh ;;
	# The version is read on the host: the container has no view of a worktree's .git file target.
	rootfs) root env VERSION="$(version)" scripts/build-rootfs.sh ;;
	image) run env VERSION="$(version)" scripts/make-image.sh ;;
	# initramfs is FEL-only, so not part of a release.
	all) for s in uboot kernel apps rootfs image; do ./build.sh "$s"; done ;;
	run) [ $# -gt 0 ] || usage; run "$@" ;;
	*) usage ;;
esac
