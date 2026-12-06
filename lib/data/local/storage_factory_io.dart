import 'package:my_expense_book/data/local/json_file_storage.dart';
import 'package:my_expense_book/data/local/storage_service.dart';

StorageService createDefaultStorageService() => JsonFileStorage();
