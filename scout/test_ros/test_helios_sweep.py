#!/usr/bin/env python3
"""Render the launch and exercise the converter with actual ROS messages."""
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
import unittest
from unittest.mock import Mock
import xml.etree.ElementTree as ET

from geometry_msgs.msg import Point32
import roslaunch
import rospy
from sensor_msgs import point_cloud2
from sensor_msgs.msg import PointCloud, PointField

PACKAGE = Path(__file__).resolve().parents[1]
loader = SourceFileLoader('pc2', str(PACKAGE / 'scripts/pointcloud_to_pointcloud2'))
pc2 = module_from_spec(spec_from_loader('pc2', loader))
loader.exec_module(pc2)


def raw(t, frame='rslidar', offset=0):
    msg = PointCloud()
    msg.header.stamp = rospy.Time.from_sec(t)
    msg.header.frame_id = frame
    # Non-divisible width tests sector boundaries. One ray misses.
    msg.points = [Point32(offset + i + 1, 0, 0) for i in range(10)]
    msg.points[1].x = float('inf')
    return msg


class SweepTest(unittest.TestCase):
    def test_launch_renders_actual_sensor_and_converter_settings(self):
        for n in (1, 4):
            config = roslaunch.config.ROSLaunchConfig()
            args = ['world_name:=unused.world', 'gui:=false', 'rviz:=false',
                    'simulation_service_ref_json:={}', 'target_id:=scan_test']
            if n > 1:
                args.append('rslidar_subscans:=' + str(n))
            roslaunch.xmlloader.XmlLoader().load(str(PACKAGE / 'launch/helios16.launch'),
                                                config, argv=args, verbose=False)
            robot = ET.fromstring(config.params['/robot_description'].value)
            sensor = robot.find(".//sensor[@name='helios16']")
            self.assertEqual(float(sensor.findtext('update_rate')), n * 10)
            self.assertEqual(sensor.findtext('plugin/frameName'), 'rslidar')
            for key, expected in [('subscans', n), ('scan_rate_hz', 10),
                                  ('horizontal_samples', 900), ('vertical_samples', 16)]:
                self.assertEqual(config.params['/rslidar_points_pc2/' + key].value, expected)

    def test_default_cloud_has_no_artificial_time(self):
        pub = Mock()
        pc2.convert(raw(3.), pub)
        msg, = pub.publish.call_args[0]
        self.assertEqual(msg.point_step, 22)
        self.assertEqual(msg.width, 9)
        self.assertEqual([f.name for f in msg.fields], ['x', 'y', 'z', 'intensity', 'ring'])

    def test_point_geometry_comes_from_its_timestamped_update(self):
        scan = pc2.RollingScan(5, 2, 2, 10)
        self.assertIsNone(scan.update(raw(3.)))
        cloud = scan.update(raw(3.05, offset=10))
        self.assertEqual(cloud.header.stamp, rospy.Time.from_sec(3.))
        self.assertEqual(cloud.header.frame_id, 'rslidar')
        self.assertEqual(cloud.point_step, 32)
        self.assertEqual(cloud.fields[-1], PointField('timestamp', 24, PointField.FLOAT64, 1))
        values = list(point_cloud2.read_points(cloud, field_names=('x', 'ring', 'timestamp')))
        self.assertEqual([(x, r) for x, r, t in values], [
            (1, 0), (6, 1), (7, 1), (13, 0), (18, 1), (14, 0), (19, 1), (15, 0), (20, 1)])
        for x, r, stamp in values:
            self.assertAlmostEqual(stamp, 3. if x <= 10 else 3.05)

    def test_mixed_epochs_frames_gaps_and_missing_rows(self):
        scan = pc2.RollingScan(5, 2, 2, 10)
        for msg in (raw(10), raw(10.2), raw(10.2), raw(10.25, 'other'), raw(1)):
            self.assertIsNone(scan.update(msg))
        bad = raw(1.05)
        bad.points.pop()
        with self.assertRaises(ValueError):
            scan.update(bad)
        self.assertIsNone(scan.update(raw(1.1)))
        self.assertAlmostEqual(scan.update(raw(1.15)).header.stamp.to_sec(), 1.1)
        for n, hz in [(6, 10), (0, 10), (2, 0), (2, float('nan'))]:
            with self.assertRaises(ValueError):
                pc2.RollingScan(5, 2, n, hz)


if __name__ == '__main__':
    unittest.main()
