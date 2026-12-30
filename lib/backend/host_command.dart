import 'dart:io';

/// A command and its arguments, optionally routed to the Flatpak host.
class HostCommand {
  const HostCommand(this.executable, this.args);

  final String executable;
  final List<String> args;

  List<String> get argv => [executable, ...args];
}

bool detectFlatpak() =>
    detectFlatpakFrom(
      environment: Platform.environment,
      flatpakInfoExists: () => File('/.flatpak-info').existsSync(),
    );

bool detectFlatpakFrom({
  required Map<String, String> environment,
  required bool Function() flatpakInfoExists,
}) =>
    (environment['FLATPAK_ID']?.isNotEmpty ?? false) || flatpakInfoExists();

HostCommand wrapHostCommand(
  String executable,
  List<String> args, {
  required bool isFlatpak,
}) {
  if (!isFlatpak) {
    return HostCommand(executable, List<String>.unmodifiable(args));
  }
  return HostCommand(
    'flatpak-spawn',
    List<String>.unmodifiable(['--host', executable, ...args]),
  );
}
