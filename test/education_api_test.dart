import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myportofolio_mobile/models/education.dart';
import 'package:myportofolio_mobile/services/api_client.dart';

const _education = Education(
  id: 'server-id',
  institution: 'Universitas Indonesia',
  degree: 'Ilmu Komputer',
  startYear: '2024',
  description: 'Pemrograman dan desain.',
  starCount: 2,
  isStarred: true,
  starredByNames: 'Reviewer',
);

const _requestBody = {
  'institution': 'Universitas Indonesia',
  'degree': 'Ilmu Komputer',
  'start_year': '2024',
  'end_year': 'Present',
  'description': 'Pemrograman dan desain.',
};

void main() {
  test('Public GET decodes a list and defaults missing metadata', () async {
    final api = ApiClient(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/educations/');
        expect(request.headers['authorization'], isNull);
        final json = {..._requestBody, 'end_year': null, 'id': 'server-id'};
        return http.Response(
          jsonEncode([
            json,
            {...json, 'starred_by_names': ''},
            {...json, 'starred_by_names': 'Reviewer, Editor'},
          ]),
          200,
        );
      }),
    );
    addTearDown(api.close);

    final items = await api.getEducations();
    final item = items.first;
    expect(item.id, 'server-id');
    expect(item.endYear, 'Present');
    expect(item.starCount, 0);
    expect(item.isStarred, isFalse);
    expect(item.starredByNames, isEmpty);
    expect(items[1].starredByNames, isEmpty);
    expect(items[2].starredByNames, 'Reviewer, Editor');
  });

  test(
    'Authenticated POST sends writable fields and surfaces status',
    () async {
      var calls = 0;
      final api = ApiClient(
        client: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/v1/educations/');
          expect(request.headers['authorization'], 'Token test-token');
          expect(jsonDecode(request.body), _requestBody);
          if (++calls == 2) return http.Response('{"detail":"Forbidden"}', 403);
          return http.Response(
            jsonEncode({..._requestBody, 'id': 'created-id', 'star_count': 0}),
            201,
          );
        }),
      );
      addTearDown(api.close);

      final saved = await api.createEducation(_education, token: 'test-token');
      expect(saved.id, 'created-id');
      await expectLater(
        api.createEducation(_education, token: 'test-token'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.statusCode,
            'status',
            403,
          ),
        ),
      );
    },
  );
}
