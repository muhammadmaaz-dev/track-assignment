import 'package:appwrite/appwrite.dart';

const String appwriteEndpoint = 'https://fra.cloud.appwrite.io/v1';
const String appwriteProjectId = '6b095254002f807720b1';
const String appwriteProjectName = 'Kato';
const String appwriteDatabaseId = '6b0957670013cdc27126';
const String appwriteCollectionId = '6b09577c0009364a4691';

final Client client = Client()
  ..setEndpoint(appwriteEndpoint)
  ..setProject(appwriteProjectId);

final Databases databases = Databases(client);
final TablesDB tablesDB = TablesDB(client);

