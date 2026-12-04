import 'ads_platform.dart';

/// Web: there is no AppLovin MAX, so no ads.
AdsPlatform createMaxAdsPlatform() => const NoAdsPlatform();
