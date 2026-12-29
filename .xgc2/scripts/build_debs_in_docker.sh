#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

DOCKER_IMAGE="${DOCKER_IMAGE:-ghcr.io/xgc-team/xgc2-images/xgc2-build-focal-full-noetic:1.0.11@sha256:6b1d4d63de788034a79c7e5531f93a48e25aaf0e62a8f839d7adcc37d438c99c}"
WORK_DIR="${WORK_DIR:-${REPO_ROOT}/.work/docker}"
OUTPUT_DIR="${OUTPUT_DIR:-${REPO_ROOT}/debs}"
INSTALL_CHECK="${INSTALL_CHECK:-true}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --image)
      DOCKER_IMAGE="$2"
      shift 2
      ;;
    --work-dir)
      WORK_DIR="$2"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --skip-install-check)
      INSTALL_CHECK=false
      shift
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

mkdir -p "${WORK_DIR}" "${OUTPUT_DIR}"

docker pull "${DOCKER_IMAGE}"
docker run --rm \
  -e XGC2_DEPENDENCY_SET_DIGEST="${XGC2_DEPENDENCY_SET_DIGEST:-}" \
  -e SOURCE_DATE_EPOCH \
  -e XGC2_APT_SOURCE_URL \
  -e XGC2_APT_OVERLAY_URL="${XGC2_APT_OVERLAY_URL:-}" \
  -e DEBIAN_FRONTEND=noninteractive \
  -e INSTALL_CHECK="${INSTALL_CHECK}" \
  -v "${REPO_ROOT}:/workspace/xgc2-gazebo-sim-scout:ro" \
  -v "${WORK_DIR}:/workspace/work" \
  -v "${OUTPUT_DIR}:/workspace/out" \
  "${DOCKER_IMAGE}" \
  bash -lc '
    set -euo pipefail

    export DEBIAN_FRONTEND=noninteractive
    bash /workspace/xgc2-gazebo-sim-scout/.xgc2/scripts/product-apt.sh focal
    export CC=/usr/bin/clang-10 CXX=/usr/bin/clang++-10
    apt-get update -o Dir::Etc::sourcelist=sources.list.d/xgc2.list -o Dir::Etc::sourceparts=""
    scene_version="$(bash /workspace/xgc2-gazebo-sim-scout/.xgc2/scripts/sdk-version.sh ros-noetic-xgc-gazebo-scene focal)"
    math_version="$(bash /workspace/xgc2-gazebo-sim-scout/.xgc2/scripts/sdk-version.sh libxgc-math-control-dev focal)"
    apt-get install -y --no-install-recommends \
      "ros-noetic-xgc-gazebo-scene=$scene_version" \
      "libxgc-math-control-dev=$math_version" \
      "ros-noetic-scout-msgs=2.0.0-4" \
      "ros-noetic-xgc-gazebo-sim-worlds=$scene_version" \
      ros-noetic-xgc-scout-description \
      "ros-noetic-xgc-simple-lidar=$scene_version"

    for pair in "ros-noetic-scout-msgs=2.0.0-4" "libxgc-math-control-dev=$math_version" "ros-noetic-xgc-gazebo-scene=$scene_version" "ros-noetic-xgc-gazebo-sim-worlds=$scene_version" "ros-noetic-xgc-simple-lidar=$scene_version"; do
      test "$(dpkg-query -W -f="\${Version}" "${pair%%=*}")" = "${pair#*=}"
    done

    # This gate reads installed CAD and imports ROS. Run inside the pinned Noetic image.
    (cd /workspace/xgc2-gazebo-sim-scout && bash .xgc2/scripts/check_package_compliance.sh)

    rm -rf /workspace/work/src /workspace/work/build /workspace/work/devel /workspace/work/install-root
    mkdir -p /workspace/work/src
    rsync -a --delete --exclude=.git --exclude=.work --exclude=.ci --exclude=debs /workspace/xgc2-gazebo-sim-scout/scout/ /workspace/work/src/

    cd /workspace/work
    set +u
    source /opt/ros/noetic/setup.bash
    set -u
    python3 /workspace/xgc2-gazebo-sim-scout/scout/test_ros/test_simple_lidar.py
    python3 /workspace/xgc2-gazebo-sim-scout/scout/test_ros/test_helios_sweep.py
    DESTDIR=/workspace/work/install-root catkin_make -j2 -l2 install \
      -DCMAKE_INSTALL_PREFIX=/opt/ros/noetic \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_CXX_FLAGS_RELEASE="-O3 -DNDEBUG" \
      -DCMAKE_C_FLAGS_RELEASE="-O3 -DNDEBUG"

    LIBGL_ALWAYS_SOFTWARE=1 catkin_make -j2 -l2 test
    catkin_test_results

    /workspace/xgc2-gazebo-sim-scout/.xgc2/scripts/package_debs.sh \
      --install-root /workspace/work/install-root \
      --output-dir /workspace/out

    if [[ "${INSTALL_CHECK}" == "true" ]]; then
      apt-get install -y /workspace/out/*.deb
      /workspace/xgc2-gazebo-sim-scout/.xgc2/scripts/check_installed_packages.sh
    fi
  '

echo "Debian package output:"
find "${OUTPUT_DIR}" -maxdepth 1 -type f -name "*.deb" -print | sort
