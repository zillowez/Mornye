import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/services/link/client/link_client_network.dart';

void main() {
  Future<bool> check(
    List<ConnectivityResult> results, [
    Map<String, String> interfaces = const {},
  ]) => linkOnLocalNetwork(
    connectivity: () async => results,
    interfaces: () async => [
      for (final MapEntry(:key, :value) in interfaces.entries)
        (name: key, addresses: [InternetAddress(value)]),
    ],
  );

  test('Wi-Fi and Ethernet need no look at the interfaces', () async {
    for (final result in [
      ConnectivityResult.wifi,
      ConnectivityResult.ethernet,
    ]) {
      expect(
        await linkOnLocalNetwork(
          connectivity: () async => [result],
          interfaces: () => fail('The interfaces were read'),
        ),
        isTrue,
      );
    }
  });

  test('a phone that shares its mobile data is on a local network', () async {
    for (final name in [
      'wlan0',
      'wlan1',
      'swlan0',
      'softap0',
      'ap0',
      'ap_br_wlan0',
      'rndis0',
      'usb0',
      'ncm0',
      'bt-pan',
      'bridge100',
    ]) {
      expect(
        await check(
          [ConnectivityResult.mobile],
          {'rmnet_data0': '10.20.30.40', name: '10.193.3.90'},
        ),
        isTrue,
        reason: name,
      );
    }
  });

  test('a hotspot counts without mobile data', () async {
    expect(
      await check([ConnectivityResult.none], {'ap0': '192.168.43.1'}),
      isTrue,
    );
  });

  test('mobile data and a VPN alone are no local network', () async {
    expect(
      await check(
        [ConnectivityResult.mobile, ConnectivityResult.vpn],
        {
          'rmnet_data0': '10.20.30.40',
          'v4-rmnet_data0': '192.0.0.4',
          'ccmni0': '10.20.30.41',
          'pdp_ip0': '10.20.30.42',
          'tun0': '10.2.0.2',
        },
      ),
      isFalse,
    );
  });

  test('an interface without a usable address does not count', () async {
    expect(await check([ConnectivityResult.mobile]), isFalse);
    expect(
      await check([ConnectivityResult.mobile], {'wlan0': '169.254.10.20'}),
      isFalse,
    );
    expect(
      await check([ConnectivityResult.mobile], {'wlan0': 'fe80::1'}),
      isFalse,
    );
  });

  test('a failed check warns only when mobile data is known', () async {
    expect(
      await linkOnLocalNetwork(
        connectivity: () async => throw StateError('no plugin'),
        interfaces: () async => [],
      ),
      isTrue,
    );
    expect(
      await linkOnLocalNetwork(
        connectivity: () async => [ConnectivityResult.mobile],
        interfaces: () async => throw const SocketException('denied'),
      ),
      isFalse,
    );
  });
}
