import 'core/update.dart';

/// The version of this build. Only one from a release carries its bare number.
const _name = '1.0.1', _test = 1, _release = bool.fromEnvironment('RELEASE');
final appBuild = Version.parse(_release ? _name : '$_name-test.$_test')!;
