import 'package:http/http.dart' as http;

/// Turns a 5xx into a [http.ClientException] so the Community api reports
/// `unavailable`; Task 5 passes it to `Supabase.initialize(httpClient:)`.
class UnavailableOn5xxClient extends http.BaseClient {
  UnavailableOn5xxClient([http.Client? inner])
    : _inner = inner ?? http.Client();

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    if (response.statusCode < 500) return response;
    // Drain the body so the connection can be reused before failing.
    await response.stream.drain<void>();
    throw http.ClientException('server_unavailable', request.url);
  }

  @override
  void close() => _inner.close();
}
