part of 'online_api.dart';

extension BookingPaymentsApi on OnlineApi {
  Future<Map<String, dynamic>> ownerBankAccount() async =>
      await _request('GET', 'api/owner/bank-account') as Map<String, dynamic>;
  Future<Map<String, dynamic>> saveOwnerBankAccount(
    Map<String, Object?> input,
  ) async =>
      await _request('PUT', 'api/owner/bank-account', input)
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> bookingPaymentOptions(String venue) async =>
      await _request(
        'GET',
        'api/venues/${Uri.encodeComponent(venue)}/payment-options',
      ) as Map<String, dynamic>;
  Future<void> bookingUploadProof(
    String booking,
    String requestId,
    String revision,
    PickedPaymentUpload file,
  ) async {
    await ensureSession();
    final request =
        http.MultipartRequest(
            'POST',
            base.replace(
              path:
                  '${base.path.replaceAll(RegExp(r'/$'), '')}/api/bookings/${Uri.encodeComponent(booking)}/proof',
            ),
          )
          ..fields.addAll({'requestId': requestId, 'revision': revision})
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              file.bytes,
              filename: file.name,
            ),
          );
    await _mediaResponse(request);
  }

  Future<Uint8List> bookingReadProof(String id) async {
    await ensureSession();
    return (await _mediaResponse(
      http.Request(
        'GET',
        base.replace(
          path:
              '${base.path.replaceAll(RegExp(r'/$'), '')}/api/booking-proofs/${Uri.encodeComponent(id)}',
        ),
      ),
    )).bodyBytes;
  }

  Future<void> bookingReviewPayment(
    String id,
    Map<String, Object?> input,
  ) async {
    await _request(
      'POST',
      'api/bookings/${Uri.encodeComponent(id)}/payment-review',
      input,
    );
  }
}

class PickedPaymentUpload {
  const PickedPaymentUpload(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}
