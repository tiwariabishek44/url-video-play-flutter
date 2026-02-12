/// Placeholder — wire up Dio / http here.
/// Kept minimal; the focus of this blueprint is the media layer.
abstract class ApiClient {
  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query});
  Future<Map<String, dynamic>> post(String path, {dynamic body});
}
