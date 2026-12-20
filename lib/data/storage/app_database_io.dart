import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

Future<Database> openAppDatabase() async {
  final directory = await getApplicationSupportDirectory();
  await directory.create(recursive: true);
  final path = '${directory.path}${Platform.pathSeparator}lyr.db';
  return databaseFactoryIo.openDatabase(path);
}
