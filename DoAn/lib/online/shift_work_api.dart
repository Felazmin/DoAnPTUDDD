part of 'online_api.dart';

extension ShiftWorkApi on OnlineApi {
  Future<List<Map<String, dynamic>>> weekShifts(
    DateTime from,
    DateTime to,
  ) async => (await _request(
    'GET',
    'api/staff/shifts?from=${from.toIso8601String().split('T').first}&to=${to.toIso8601String().split('T').first}',
  ) as List).cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> shiftChanges(String state, int page) async =>
      await _request('GET', 'api/staff/shift-changes?state=$state&page=$page')
          as Map<String, dynamic>;
  Future<void> requestShiftChange(String id, Map<String, Object?> body) async {
    await _request('POST', 'api/staff/shifts/$id/change', body);
  }

  Future<void> reviewShiftChange(String id, Map<String, Object?> body) async {
    await _request('POST', 'api/staff/shift-changes/$id/decision', body);
  }

  Future<void> withdrawShiftChange(String id, Map<String, Object?> body) async {
    await _request('POST', 'api/staff/shift-changes/$id/withdraw', body);
  }

  Future<void> clockShift(
    String id,
    String action,
    Map<String, Object?> body,
  ) async {
    await _request('POST', 'api/staff/shifts/$id/clock/$action', body);
  }
}
