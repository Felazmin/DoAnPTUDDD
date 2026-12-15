part of 'online_api.dart';

extension ReviewApi on OnlineApi {
  Future<List<Map<String, dynamic>>> submissions(String venue) async =>
      (await _request(
        'GET',
        'api/owner/venues/${Uri.encodeComponent(venue)}/submissions',
      ) as List).cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> submitVenue(
    String venue,
    Map<String, Object?> input,
  ) async => await _request(
    'POST',
    'api/owner/venues/${Uri.encodeComponent(venue)}/submission',
    input,
  ) as Map<String, dynamic>;
  Future<void> withdrawVenue(
    String venue,
    Map<String, dynamic> submission,
  ) async {
    await _request(
      'POST',
      'api/owner/venues/${Uri.encodeComponent(venue)}/submission/${submission['id']}/withdraw',
      {'revision': submission['revision']},
    );
  }

  Future<Map<String, dynamic>> reviewQueue(String state, int page) async =>
      await _request('GET', 'api/admin/submissions?state=$state&page=$page')
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> reviewDetail(String id) async =>
      await _request('GET', 'api/admin/submissions/$id')
          as Map<String, dynamic>;
  Future<void> decideReview(String id, Map<String, Object?> input) async {
    await _request('POST', 'api/admin/submissions/$id/decision', input);
  }

  Future<Map<String, dynamic>> adminDirectory(int kind, int page) async =>
      await _request(
        'GET',
        kind == 0
            ? 'api/admin/venues?page=$page'
            : 'api/admin/users?role=${kind == 1 ? 'owner' : 'all'}&page=$page',
      ) as Map<String, dynamic>;
  Future<void> adminStatus(
    int kind,
    String id,
    Map<String, Object?> input,
  ) async {
    await _request(
      'POST',
      'api/admin/${kind == 0 ? 'venues' : 'users'}/$id/status',
      input,
    );
  }
}
