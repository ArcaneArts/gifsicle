import 'package:gifsicle/gifsicle.dart';

Future<void> main() async {
  bool supported = await Gifsicle.isSupported();
  print('gifsicle supported: $supported');

  if (!supported) {
    return;
  }

  GifsicleClient client = GifsicleClient();
  String version = await client.version();
  print(version);
}
