import 'api_client.dart';

/// Endpoints behind the agenda. The trailing slashes matter: without them the
/// API answers with a redirect.
class AgendaApi {
  final ApiClient _client;

  AgendaApi(this._client);

  Future<List<dynamic>> getClasses() async {
    return await _client.getJson('/classes/') as List<dynamic>;
  }

  Future<List<dynamic>> getSlots(String userId) async {
    return await _client.getJson(
      '/fixed-availability/',
      query: {'user_id': userId},
    ) as List<dynamic>;
  }

  Future<void> createSlot(Map<String, dynamic> body) {
    return _client.postJson('/fixed-availability/', body);
  }

  Future<void> updateSlot(String id, Map<String, dynamic> body) {
    return _client.putJson('/fixed-availability/$id', body);
  }

  Future<void> deleteSlot(String id) {
    return _client.delete('/fixed-availability/$id');
  }

  Future<List<dynamic>> getRecords({
    required String userId,
    required String from,
    required String to,
  }) async {
    return await _client.getJson(
      '/attendance-records/',
      query: {'user_id': userId, 'date_from': from, 'date_to': to},
    ) as List<dynamic>;
  }

  Future<void> createRecord(Map<String, dynamic> body) {
    return _client.postJson('/attendance-records/', body);
  }

  Future<void> updateRecord(String id, Map<String, dynamic> body) {
    return _client.putJson('/attendance-records/$id', body);
  }

  Future<void> deleteRecord(String id) {
    return _client.delete('/attendance-records/$id');
  }
}
