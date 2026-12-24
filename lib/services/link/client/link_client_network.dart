import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

/// A network interface with its addresses, as far as this check reads it.
typedef LinkNetworkInterface = ({String name, List<InternetAddress> addresses});

/// Interfaces that serve a local network, by the names Android and iOS give
/// them: Wi-Fi and its hotspot (`wlan0`, `ap0`, `swlan0`, `softap0`,
/// `ap_br_wlan0`), USB, Ethernet and Bluetooth tethering, and Personal
/// Hotspot (`bridge100`). Mobile data (`rmnet`, `ccmni`, `pdp_ip`) and VPNs
/// (`tun`) are left out: they have private addresses too, but no devices.
final _localInterface = RegExp(
  r'^(?:(?:wlan|swlan|softap|wigig|ap|usb|rndis|ncm|eth|bridge)\d+'
  r'|ap_br_\w+|bt-pan)$',
);

/// Whether other devices can be on a network with this phone: it is on Wi-Fi
/// or Ethernet, or it shares its own connection with them. A phone that is
/// the hotspot reports mobile data only, so its interfaces decide then.
Future<bool> linkOnLocalNetwork({
  required Future<List<ConnectivityResult>> Function() connectivity,
  Future<List<LinkNetworkInterface>> Function() interfaces = _interfaces,
}) async {
  try {
    final results = await connectivity();
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      return true;
    }
  } catch (_) {
    // Unknown: do not warn about something we could not check.
    return true;
  }
  try {
    return (await interfaces()).any(
      (interface) =>
          _localInterface.hasMatch(interface.name) &&
          interface.addresses.any(
            (address) =>
                address.type == InternetAddressType.IPv4 &&
                !address.isLoopback &&
                !address.isLinkLocal,
          ),
    );
  } catch (_) {
    return false;
  }
}

Future<List<LinkNetworkInterface>> _interfaces() async => [
  for (final interface in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  ))
    (name: interface.name, addresses: interface.addresses),
];
