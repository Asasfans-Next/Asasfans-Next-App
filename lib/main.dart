import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/asasfans_app.dart';
import 'app/glass_providers.dart';
import 'shared/widgets/media_disk_image.dart';
import 'shared/widgets/media_image_policy.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaImagePolicy.previewSource = DiskCachedImage.new;
  if (defaultTargetPlatform == TargetPlatform.android) {
    // Takes effect from Android 10; older systems keep their own bars.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Asasfans Next',
    ], await rootBundle.loadString('LICENSE'));
    yield LicenseEntryWithLineBreaks([
      'LoveIwara glass integration',
    ], await rootBundle.loadString('third_party/LoveIwara-LICENSE'));
    yield LicenseEntryWithLineBreaks([
      'Asasfans Title (Douyin Sans)',
    ], await rootBundle.loadString('assets/fonts/DouyinSans-OFL.txt'));
  });
  runApp(
    ProviderScope(
      overrides: [observeGlassRendererErrors()],
      child: const AsasfansApp(),
    ),
  );
}
