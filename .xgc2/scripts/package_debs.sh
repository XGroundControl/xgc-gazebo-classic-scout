#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

INSTALL_ROOT=""
OUTPUT_DIR=""
ROS_DISTRO="${ROS_DISTRO:-noetic}"

product_version() {
  local descriptor="${REPO_ROOT}/.xgc2/product.yml"
  [[ -f "$descriptor" ]] || descriptor="${REPO_ROOT}/.xgc2/release.yml"
  awk -F': *' '/^version:[[:space:]]*/ {print $2; exit}' "$descriptor"
}

VERSION="${PACKAGE_VERSION:-$(product_version)}"
if [[ -z "${VERSION}" ]]; then
  echo "package version is missing; set PACKAGE_VERSION or .xgc2/product.yml version" >&2
  exit 1
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-root)
      INSTALL_ROOT="$2"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="$2"
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "${INSTALL_ROOT}" || -z "${OUTPUT_DIR}" ]]; then
  echo "--install-root and --output-dir are required" >&2
  exit 1
fi

ARCH="$(dpkg --print-architecture)"
PREFIX="/opt/ros/${ROS_DISTRO}"
PREFIX_ROOT="${INSTALL_ROOT}${PREFIX}"
BUILD_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "${BUILD_DIR}"
}
trap cleanup EXIT

mkdir -p "${OUTPUT_DIR}"
rm -f "${OUTPUT_DIR}"/*.deb

copy_path() {
  local src="$1"
  local dst_root="$2"
  if [[ -e "${src}" ]]; then
    mkdir -p "${dst_root}$(dirname "${src#${INSTALL_ROOT}}")"
    cp -a "${src}" "${dst_root}${src#${INSTALL_ROOT}}"
  fi
}

copy_ros_package_paths() {
  local ros_pkg="$1"
  local dst_root="$2"

  copy_path "${PREFIX_ROOT}/share/${ros_pkg}" "${dst_root}"
  copy_path "${PREFIX_ROOT}/lib/${ros_pkg}" "${dst_root}"
  copy_path "${PREFIX_ROOT}/include/${ros_pkg}" "${dst_root}"
}

copy_libs() {
  local dst_root="$1"
  shift
  local lib
  for lib in "$@"; do
    copy_path "${PREFIX_ROOT}/lib/${lib}.a" "${dst_root}"
    copy_path "${PREFIX_ROOT}/lib/${lib}.so" "${dst_root}"
  done
}

write_copyright() {
  local pkg_root="$1"
  local package="$2"
  local doc_dir="${pkg_root}/usr/share/doc/${package}"
  local bsd3_lic="${REPO_ROOT}/LICENSES/BSD-3-Clause.txt"
  local weston_lic="${REPO_ROOT}/LICENSES/westonrobot-scout_ros-LICENSE.txt"
  local wheel_xacro="${REPO_ROOT}/scout/urdf/scout_mini_wheel_1.xacro"
  local block_laser="${REPO_ROOT}/scout/vendor/gazebo_ros_block_laser.cpp"
  local apache2_lic="${REPO_ROOT}/LICENSES/Apache-2.0.txt"

  local req
  for req in "${bsd3_lic}" "${weston_lic}" "${wheel_xacro}" "${block_laser}" "${apache2_lic}"; do
    test -s "${req}" || { echo "missing required license/notice input: ${req}" >&2; exit 1; }
  done

  mkdir -p "${doc_dir}"
  {
    printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\n'
    printf 'Upstream-Name: gazebo_sim_scout\n'
    printf 'Source: https://github.com/westonrobot/scout_ros\n'
    printf '        https://github.com/agilexrobotics/ugv_gazebo_sim\n'
    printf '        https://github.com/husky/husky_simulator\n'
    printf '        https://github.com/ros-simulation/gazebo_ros_pkgs\n\n'

    printf '===== SECTION 1: Upstream Clearpath Robotics, Ruixiang Du / WestonRobot, and AgileX Robotics =====\n'
    printf 'Files: scout/launch/simple.launch scout/urdf/scout_mini_wheel_1.xacro\n'
    printf '       scout/urdf/scout_mini_wheel_2.xacro scout/urdf/scout_mini_wheel_3.xacro\n'
    printf '       scout/urdf/scout_mini_wheel_4.xacro scout/urdf/scout_wheel.gazebo\n'
    printf '       scout/include/scout_gazebo/scout_skid_steer.hpp scout/src/scout_skid_steer.cpp\n'
    printf '       scout/package.xml scout/CHANGELOG.md scout/CMakeLists.txt\n'
    printf 'Source: https://github.com/westonrobot/scout_ros\n'
    printf '        https://github.com/agilexrobotics/ugv_gazebo_sim\n'
    printf '        https://github.com/husky/husky_simulator\n'
    printf 'Copyright: Copyright (c) 2015, Clearpath Robotics, Inc. All rights reserved.\n'
    printf '           Copyright (c) 2019, Ruixiang Du (rdu)\n'
    printf '           Copyright (c) 2020, WestonRobot (Weston Robot Pte. Ltd.)\n'
    printf '           Copyright (c) 2021-2025, AgileX Robotics contributors\n'
    printf 'Comment: Modified by XGC2 contributors: adapted Scout Gazebo Classic URDF/xacro and skid-steer wheel drive for native XGC2 Gazebo scene integration, command delay, and chassis HOLD support.\n'
    printf 'License: BSD-3-Clause\n\n'
    sed -n '3,26p' "${wheel_xacro}" | tr -d '\r'
    printf '\n'
    tr -d '\r' < "${weston_lic}"
    printf '\n'

    printf '===== SECTION 2: Open Source Robotics Foundation (gazebo_ros_block_laser) =====\n'
    printf 'Files: scout/vendor/gazebo_ros_block_laser.cpp (libscout_gazebo_ros_block_laser.so)\n'
    printf 'Source: https://github.com/ros-simulation/gazebo_ros_pkgs (2.9.3)\n'
    printf 'Copyright: 2013 Open Source Robotics Foundation\n'
    printf 'Comment: Adapted from gazebo_ros_pkgs 2.9.3 by XGC2 contributors with updated range and angle handling.\n'
    printf 'License: Apache-2.0\n\n'
    sed -n '5,17p' "${block_laser}" | tr -d '\r'
    printf '\n'
    tr -d '\r' < "${apache2_lic}"
    printf '\n'

    printf '===== SECTION 3: XGC2 additions and modifications =====\n'
    printf 'Files: scout/src/gazebo_model_ground_truth.cpp scout/src/scout_implicit_wheel_plugin.cpp\n'
    printf '       scout/src/scout_skid_steer_model_plugin.cpp scout/src/scout_unicycle_plugin.cpp\n'
    printf '       scout/src/scout_wheel_diagnostics.cpp scout/src/scout_wheel_velocity_controller.cpp\n'
    printf '       scout/src/sim_scout_status.cpp scout/include/scout_gazebo/command_delay.hpp\n'
    printf '       scout/launch/*.launch scout/scripts/* scout/config/* scout/urdf/* scout/process-definitions/*\n'
    printf 'Copyright: Copyright (c) 2026, XGC2 contributors\n'
    printf 'License: BSD-3-Clause\n\n'
    tr -d '\r' < "${bsd3_lic}"
  } > "${doc_dir}/copyright"
  chmod 0644 "${doc_dir}/copyright"
  test -s "${doc_dir}/copyright"
}

write_control() {
  local pkg_root="$1"
  local package="$2"
  local depends="$3"
  local description="$4"
  local extra_fields="${5:-}"

  mkdir -p "${pkg_root}/DEBIAN" "${pkg_root}/usr/share/doc/${package}"
  {
    cat <<EOF
Package: ${package}
Version: ${VERSION}
Section: misc
Priority: optional
Architecture: ${ARCH}
Maintainer: XGroundControl Maintainers <apt@xgroundcontrol.com>
Depends: ${depends}
EOF
    if [[ -n "${extra_fields}" ]]; then
      printf '%s\n' "${extra_fields}"
    fi
    cat <<EOF
Description: ${description}
EOF
  } > "${pkg_root}/DEBIAN/control"
  printf 'xgc2 gz-classic scout package\n' > "${pkg_root}/usr/share/doc/${package}/README"
  write_copyright "${pkg_root}" "${package}"
  chmod 0755 "${pkg_root}/DEBIAN"
}

build_deb() {
  local package="$1"
  local ros_pkg="$2"
  local depends="$3"
  local description="$4"
  shift 4
  local extra_fields=""
  if [[ "$#" -gt 0 ]]; then
    extra_fields="$1"
    shift
  fi

  local pkg_root="${BUILD_DIR}/${package}"
  rm -rf "${pkg_root}"
  mkdir -p "${pkg_root}"

  if [[ -n "${ros_pkg}" ]]; then
    copy_ros_package_paths "${ros_pkg}" "${pkg_root}"
  fi
  if [[ "$#" -gt 0 ]]; then
    copy_libs "${pkg_root}" "$@"
  fi

  if [[ "${ros_pkg}" == "gazebo_sim_scout" ]]; then
    install -D -m 0644 "${REPO_ROOT}/scout/process-definitions/scout-gazebo-runtime.json" \
      "${pkg_root}/usr/share/xgc2/process-definitions/scout-gazebo-runtime.json"
  fi

  write_control "${pkg_root}" "${package}" "${depends}" "${description}" "${extra_fields}"
  fakeroot dpkg-deb --build "${pkg_root}" "${OUTPUT_DIR}/${package}_${VERSION}_${ARCH}.deb" >/dev/null
}

gazebo_pkg="ros-noetic-xgc-gazebo-sim-scout"
description_dep="ros-noetic-xgc-scout-description (>= 0.4.10-16)"

build_deb \
  "${gazebo_pkg}" \
  "gazebo_sim_scout" \
  "ros-noetic-xgc-gazebo-scene (>= 1.5.0-15), ros-noetic-xgc-simple-lidar (>= 1.4.0-2), ${description_dep}, ros-noetic-xgc-gazebo-sim-worlds (>= 1.4.1-19), ros-noetic-scout-msgs (>= 2.0.0-4), ros-noetic-roscpp, ros-noetic-geometry-msgs, ros-noetic-gazebo-msgs, ros-noetic-sensor-msgs, ros-noetic-std-msgs, ros-noetic-tf, ros-noetic-tf2, ros-noetic-tf2-ros, ros-noetic-controller-interface, ros-noetic-controller-manager, ros-noetic-hardware-interface, ros-noetic-pluginlib, ros-noetic-gazebo-plugins, ros-noetic-gazebo-ros, ros-noetic-gazebo-ros-control, ros-noetic-joint-state-controller, ros-noetic-joint-state-publisher, ros-noetic-robot-state-publisher, ros-noetic-rostopic, ros-noetic-rviz, ros-noetic-urdf, ros-noetic-velocity-controllers, ros-noetic-xacro" \
  "XGC2 AgileX Scout Gazebo Classic simulation" \
  "Replaces: ros-noetic-xgc-scout-gazebo-sim, ros-noetic-xgc-gz-classic-scout
Conflicts: ros-noetic-xgc-scout-gazebo-sim, ros-noetic-xgc-gz-classic-scout" \
  libscout_wheel_velocity_controller

find "${OUTPUT_DIR}" -maxdepth 1 -type f -name '*.deb' -print | sort
