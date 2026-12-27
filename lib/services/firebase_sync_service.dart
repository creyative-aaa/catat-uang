import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/finance_models.dart';
import 'ios_native_bridge.dart';

class CloudUserSession {
  const CloudUserSession({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.idToken,
    required this.refreshToken,
    required this.tokenIssuedAt,
  });

  final String uid;
  final String email;
  final String displayName;
  final String idToken;
  final String refreshToken;
  final DateTime tokenIssuedAt;

  bool get isTokenStale =>
      DateTime.now().difference(tokenIssuedAt).inMinutes >= 50;

  CloudUserSession copyWith({
    String? idToken,
    String? refreshToken,
    DateTime? tokenIssuedAt,
  }) {
    return CloudUserSession(
      uid: uid,
      email: email,
      displayName: displayName,
      idToken: idToken ?? this.idToken,
      refreshToken: refreshToken ?? this.refreshToken,
      tokenIssuedAt: tokenIssuedAt ?? this.tokenIssuedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'email': email,
        'displayName': displayName,
        'idToken': idToken,
        'refreshToken': refreshToken,
        'tokenIssuedAt': tokenIssuedAt.toIso8601String(),
      };

  factory CloudUserSession.fromJson(Map<String, dynamic> json) {
    return CloudUserSession(
      uid: json['uid'] as String? ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'Pengguna',
      idToken: json['idToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String? ?? '',
      tokenIssuedAt: DateTime.tryParse(json['tokenIssuedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

class BookDataSnapshot {
  const BookDataSnapshot({
    required this.transactions,
    required this.debts,
    required this.savingsGoals,
  });

  final List<FinanceTransaction> transactions;
  final List<DebtRecord> debts;
  final List<SavingsGoal> savingsGoals;
}

class FirebaseSyncService {
  FirebaseSyncService({http.Client? client})
      : _client = client ?? http.Client();

  static const String projectId = 'extreme-phoenix-gtpdm';
  static const String databaseId = 'catatuang-db';
  static const String apiKey = 'AIzaSyCJuoWyEmbEJUX9Iq8LoLxOtOCaadKzHuA';
  static const String authWebUrl =
      'https://catatuang-sync-764497569086.asia-southeast1.run.app/ios-auth';
  static const String webCompanionUrl =
      'https://catatuang-sync-764497569086.asia-southeast1.run.app';

  static const String _docsBase =
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/$databaseId/documents';

  final http.Client _client;

  Future<CloudUserSession?> signInWithGoogleIos() async {
    final callback = await IosNativeBridge.startWebAuth(
      url: authWebUrl,
      callbackScheme: 'catatuang',
    );
    if (callback == null || callback.isEmpty) return null;

    final uri = Uri.parse(callback);
    final rawParams = uri.fragment.isNotEmpty
        ? Uri.splitQueryString(uri.fragment)
        : uri.queryParameters;

    final idToken = rawParams['idToken'] ?? '';
    final refreshToken = rawParams['refreshToken'] ?? '';
    final uid = rawParams['uid'] ?? '';
    if (idToken.isEmpty || uid.isEmpty) {
      throw Exception('Token login Google tidak lengkap.');
    }

    return CloudUserSession(
      uid: uid,
      email: (rawParams['email'] ?? '').toLowerCase(),
      displayName: rawParams['name']?.isNotEmpty == true
          ? rawParams['name']!
          : 'Pengguna',
      idToken: idToken,
      refreshToken: refreshToken,
      tokenIssuedAt: DateTime.now(),
    );
  }

  Future<CloudUserSession> ensureFreshToken(CloudUserSession session) async {
    if (!session.isTokenStale || session.refreshToken.isEmpty) {
      return session;
    }
    final res = await _client.post(
      Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'refresh_token',
        'refresh_token': session.refreshToken,
      },
    );
    if (res.statusCode != 200) {
      throw Exception('Sesi Google habis, silakan masuk ulang.');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return session.copyWith(
      idToken: body['id_token'] as String? ?? session.idToken,
      refreshToken: body['refresh_token'] as String? ?? session.refreshToken,
      tokenIssuedAt: DateTime.now(),
    );
  }

  Map<String, String> _headers(String idToken) => {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      };

  // ---------------------------------------------------------------------------
  // User Profile (/users/{uid})
  // ---------------------------------------------------------------------------

  Future<void> upsertUserProfile({
    required CloudUserSession session,
    required String familyRole,
    required String activeBookId,
  }) async {
    final url = Uri.parse('$_docsBase/users/${session.uid}');
    final res = await _client.patch(
      url,
      headers: _headers(session.idToken),
      body: jsonEncode({
        'fields': {
          'uid': _str(session.uid),
          'displayName': _str(session.displayName.isNotEmpty
              ? session.displayName
              : 'Pengguna'),
          'familyRole': _str(familyRole),
          'activeBookId': _str(activeBookId),
          'updatedAt': _ts(DateTime.now()),
        },
      }),
    );
    _checkOk(res, 'Gagal menyimpan profil pengguna');
  }

  // ---------------------------------------------------------------------------
  // Family Books (/books/{bookId})
  // ---------------------------------------------------------------------------

  Future<List<FamilyBook>> fetchBooksForUser(CloudUserSession session) async {
    final results = <String, FamilyBook>{};

    // 1. Books where user is a member
    final memberDocs = await _runBookArrayContainsQuery(
      idToken: session.idToken,
      fieldPath: 'memberIds',
      value: session.uid,
    );
    for (final b in memberDocs) {
      results[b.id] = b;
    }

    // 2. Books where user's email is invited
    if (session.email.isNotEmpty) {
      final invitedDocs = await _runBookArrayContainsQuery(
        idToken: session.idToken,
        fieldPath: 'invitedEmails',
        value: session.email.toLowerCase(),
      );
      for (final b in invitedDocs) {
        results.putIfAbsent(b.id, () => b);
      }
    }

    final list = results.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<List<FamilyBook>> _runBookArrayContainsQuery({
    required String idToken,
    required String fieldPath,
    required String value,
  }) async {
    final res = await _client.post(
      Uri.parse('$_docsBase:runQuery'),
      headers: _headers(idToken),
      body: jsonEncode({
        'structuredQuery': {
          'from': [
            {'collectionId': 'books'},
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': fieldPath},
              'op': 'ARRAY_CONTAINS',
              'value': _str(value),
            },
          },
        },
      }),
    );
    _checkOk(res, 'Gagal memuat daftar buku keluarga');
    final rows = jsonDecode(res.body) as List<dynamic>;
    final books = <FamilyBook>[];
    for (final row in rows) {
      if (row is Map<String, dynamic> && row['document'] is Map<String, dynamic>) {
        books.add(_bookFromDoc(row['document'] as Map<String, dynamic>));
      }
    }
    return books;
  }

  Future<FamilyBook> createFamilyBook({
    required CloudUserSession session,
    required String name,
    String? inviteSpouseEmail,
  }) async {
    final now = DateTime.now();
    final invites = <String>[];
    final cleanEmail = inviteSpouseEmail?.trim().toLowerCase() ?? '';
    if (cleanEmail.isNotEmpty && cleanEmail != session.email.toLowerCase()) {
      invites.add(cleanEmail);
    }

    final res = await _client.post(
      Uri.parse('$_docsBase/books'),
      headers: _headers(session.idToken),
      body: jsonEncode({
        'fields': {
          'name': _str(name.trim()),
          'ownerId': _str(session.uid),
          'memberIds': _strArray([session.uid]),
          'invitedEmails': _strArray(invites),
          'createdAt': _ts(now),
          'updatedAt': _ts(now),
        },
      }),
    );
    _checkOk(res, 'Gagal membuat buku keluarga');
    return _bookFromDoc(jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<FamilyBook> inviteSpouseToBook({
    required CloudUserSession session,
    required FamilyBook book,
    required String spouseEmail,
  }) async {
    final cleanEmail = spouseEmail.trim().toLowerCase();
    final nextInvites = {...book.invitedEmails, cleanEmail}.toList();
    return _patchBook(
      idToken: session.idToken,
      book: book,
      name: book.name,
      memberIds: book.memberIds,
      invitedEmails: nextInvites,
      updateMask: const ['invitedEmails', 'updatedAt'],
    );
  }

  Future<FamilyBook> acceptBookInvitation({
    required CloudUserSession session,
    required FamilyBook book,
  }) async {
    final nextMembers = {...book.memberIds, session.uid}.toList();
    final nextInvites = book.invitedEmails
        .where((e) => e.toLowerCase() != session.email.toLowerCase())
        .toList();
    return _patchBook(
      idToken: session.idToken,
      book: book,
      name: book.name,
      memberIds: nextMembers,
      invitedEmails: nextInvites,
      updateMask: const ['memberIds', 'invitedEmails', 'updatedAt'],
    );
  }

  Future<FamilyBook> _patchBook({
    required String idToken,
    required FamilyBook book,
    required String name,
    required List<String> memberIds,
    required List<String> invitedEmails,
    required List<String> updateMask,
  }) async {
    final query = updateMask
        .map((f) => 'updateMask.fieldPaths=${Uri.encodeQueryComponent(f)}')
        .join('&');
    final res = await _client.patch(
      Uri.parse('$_docsBase/books/${book.id}?$query'),
      headers: _headers(idToken),
      body: jsonEncode({
        'fields': {
          'name': _str(name),
          'ownerId': _str(book.ownerId),
          'memberIds': _strArray(memberIds),
          'invitedEmails': _strArray(invitedEmails),
          'createdAt': _ts(book.createdAt),
          'updatedAt': _ts(DateTime.now()),
        },
      }),
    );
    _checkOk(res, 'Gagal memperbarui buku keluarga');
    return _bookFromDoc(jsonDecode(res.body) as Map<String, dynamic>);
  }

  // ---------------------------------------------------------------------------
  // Book Subcollections: transactions, debts, savings
  // ---------------------------------------------------------------------------

  Future<BookDataSnapshot> fetchBookData({
    required CloudUserSession session,
    required String bookId,
  }) async {
    final results = await Future.wait([
      _listCollection(session.idToken, 'books/$bookId/transactions'),
      _listCollection(session.idToken, 'books/$bookId/debts'),
      _listCollection(session.idToken, 'books/$bookId/savings'),
    ]);

    return BookDataSnapshot(
      transactions: results[0].map(_txFromDoc).toList(),
      debts: results[1].map(_debtFromDoc).toList(),
      savingsGoals: results[2].map(_goalFromDoc).toList(),
    );
  }

  Future<void> upsertTransaction({
    required CloudUserSession session,
    required String bookId,
    required FinanceTransaction tx,
  }) async {
    final now = DateTime.now();
    final createdAt = tx.createdAt ?? tx.date;
    final res = await _client.patch(
      Uri.parse('$_docsBase/books/$bookId/transactions/${tx.id}'),
      headers: _headers(session.idToken),
      body: jsonEncode({
        'fields': {
          'type': _str(tx.type.name),
          'amount': _int(tx.amount),
          'categoryId': _str(tx.categoryId),
          'date': _ts(tx.date),
          'note': _str(_clip(tx.note, 240)),
          'merchant': _str(_clip(tx.merchant, 100)),
          'addedByUid': _str(tx.addedByUid.isNotEmpty ? tx.addedByUid : session.uid),
          'addedByName': _str(
            _clip(
              tx.addedByName.isNotEmpty ? tx.addedByName : session.displayName,
              80,
            ),
          ),
          'addedByRole': _str(tx.addedByRole),
          'createdAt': _ts(createdAt),
          'updatedAt': _ts(now),
        },
      }),
    );
    _checkOk(res, 'Gagal sinkronisasi transaksi');
  }

  Future<void> deleteTransaction({
    required CloudUserSession session,
    required String bookId,
    required String txId,
  }) async {
    final res = await _client.delete(
      Uri.parse('$_docsBase/books/$bookId/transactions/$txId'),
      headers: _headers(session.idToken),
    );
    if (res.statusCode != 404) {
      _checkOk(res, 'Gagal menghapus transaksi cloud');
    }
  }

  Future<void> upsertDebt({
    required CloudUserSession session,
    required String bookId,
    required DebtRecord debt,
  }) async {
    final res = await _client.patch(
      Uri.parse('$_docsBase/books/$bookId/debts/${debt.id}'),
      headers: _headers(session.idToken),
      body: jsonEncode({
        'fields': {
          'personName': _str(_clip(debt.personName, 80)),
          'type': _str(debt.type.name),
          'totalAmount': _int(debt.totalAmount),
          'paidAmount': _int(debt.paidAmount.clamp(0, debt.totalAmount)),
          'dueDate': _str(debt.dueDate?.toIso8601String() ?? ''),
          'note': _str(_clip(debt.note, 240)),
          'paymentsJson': _str(
            _clip(jsonEncode(debt.payments.map((p) => p.toJson()).toList()), 10000),
          ),
          'addedByUid':
              _str(debt.addedByUid.isNotEmpty ? debt.addedByUid : session.uid),
          'addedByName': _str(
            _clip(
              debt.addedByName.isNotEmpty ? debt.addedByName : session.displayName,
              80,
            ),
          ),
          'addedByRole': _str(debt.addedByRole),
          'createdAt': _ts(debt.createdAt),
          'updatedAt': _ts(DateTime.now()),
        },
      }),
    );
    _checkOk(res, 'Gagal sinkronisasi hutang');
  }

  Future<void> deleteDebt({
    required CloudUserSession session,
    required String bookId,
    required String debtId,
  }) async {
    final res = await _client.delete(
      Uri.parse('$_docsBase/books/$bookId/debts/$debtId'),
      headers: _headers(session.idToken),
    );
    if (res.statusCode != 404) {
      _checkOk(res, 'Gagal menghapus hutang cloud');
    }
  }

  Future<void> upsertSavingsGoal({
    required CloudUserSession session,
    required String bookId,
    required SavingsGoal goal,
  }) async {
    final res = await _client.patch(
      Uri.parse('$_docsBase/books/$bookId/savings/${goal.id}'),
      headers: _headers(session.idToken),
      body: jsonEncode({
        'fields': {
          'name': _str(_clip(goal.name, 80)),
          'targetAmount': _int(goal.targetAmount),
          'savedAmount': _int(goal.savedAmount),
          'iconId': _str(_clip(goal.iconId, 32)),
          'targetDate': _str(goal.targetDate?.toIso8601String() ?? ''),
          'note': _str(_clip(goal.note, 240)),
          'entriesJson': _str(
            _clip(jsonEncode(goal.entries.map((e) => e.toJson()).toList()), 10000),
          ),
          'addedByUid':
              _str(goal.addedByUid.isNotEmpty ? goal.addedByUid : session.uid),
          'addedByName': _str(
            _clip(
              goal.addedByName.isNotEmpty ? goal.addedByName : session.displayName,
              80,
            ),
          ),
          'addedByRole': _str(goal.addedByRole),
          'createdAt': _ts(goal.createdAt),
          'updatedAt': _ts(DateTime.now()),
        },
      }),
    );
    _checkOk(res, 'Gagal sinkronisasi tabungan');
  }

  Future<void> deleteSavingsGoal({
    required CloudUserSession session,
    required String bookId,
    required String goalId,
  }) async {
    final res = await _client.delete(
      Uri.parse('$_docsBase/books/$bookId/savings/$goalId'),
      headers: _headers(session.idToken),
    );
    if (res.statusCode != 404) {
      _checkOk(res, 'Gagal menghapus tabungan cloud');
    }
  }

  // ---------------------------------------------------------------------------
  // Firestore REST JSON Helpers
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> _listCollection(
    String idToken,
    String path,
  ) async {
    final res = await _client.get(
      Uri.parse('$_docsBase/$path?pageSize=300'),
      headers: _headers(idToken),
    );
    _checkOk(res, 'Gagal memuat koleksi $path');
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final docs = decoded['documents'] as List<dynamic>? ?? const [];
    return docs.whereType<Map<String, dynamic>>().toList();
  }

  void _checkOk(http.Response res, String label) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    throw Exception('$label (HTTP ${res.statusCode}): ${res.body}');
  }

  static String _clip(String s, int maxLen) =>
      s.length <= maxLen ? s : s.substring(0, maxLen);

  static Map<String, dynamic> _str(String v) => {'stringValue': v};
  static Map<String, dynamic> _int(int v) => {'integerValue': v.toString()};
  static Map<String, dynamic> _ts(DateTime v) =>
      {'timestampValue': v.toUtc().toIso8601String()};
  static Map<String, dynamic> _strArray(List<String> values) => {
        'arrayValue': {
          'values': values.map(_str).toList(),
        },
      };

  static String _docId(Map<String, dynamic> doc) {
    final name = doc['name'] as String? ?? '';
    return name.split('/').last;
  }

  static String _readStr(Map<String, dynamic> f, String key, [String def = '']) {
    final raw = f[key] as Map<String, dynamic>?;
    return raw?['stringValue'] as String? ?? def;
  }

  static int _readInt(Map<String, dynamic> f, String key, [int def = 0]) {
    final raw = f[key] as Map<String, dynamic>?;
    final s = raw?['integerValue'] as String?;
    if (s != null) return int.tryParse(s) ?? def;
    final n = raw?['doubleValue'] as num?;
    return n?.toInt() ?? def;
  }

  static DateTime _readTs(Map<String, dynamic> f, String key) {
    final raw = f[key] as Map<String, dynamic>?;
    final s = raw?['timestampValue'] as String? ?? '';
    return DateTime.tryParse(s)?.toLocal() ?? DateTime.now();
  }

  static List<String> _readStrArray(Map<String, dynamic> f, String key) {
    final raw = f[key] as Map<String, dynamic>?;
    final arr = raw?['arrayValue'] as Map<String, dynamic>?;
    final values = arr?['values'] as List<dynamic>? ?? const [];
    return values
        .whereType<Map<String, dynamic>>()
        .map((e) => e['stringValue'] as String? ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static FamilyBook _bookFromDoc(Map<String, dynamic> doc) {
    final f = doc['fields'] as Map<String, dynamic>? ?? const {};
    return FamilyBook(
      id: _docId(doc),
      name: _readStr(f, 'name', 'Buku Keluarga'),
      ownerId: _readStr(f, 'ownerId'),
      memberIds: _readStrArray(f, 'memberIds'),
      invitedEmails: _readStrArray(f, 'invitedEmails'),
      createdAt: _readTs(f, 'createdAt'),
      updatedAt: _readTs(f, 'updatedAt'),
    );
  }

  static FinanceTransaction _txFromDoc(Map<String, dynamic> doc) {
    final f = doc['fields'] as Map<String, dynamic>? ?? const {};
    final typeStr = _readStr(f, 'type', 'expense');
    return FinanceTransaction(
      id: _docId(doc),
      type: typeStr == 'income'
          ? TransactionType.income
          : TransactionType.expense,
      amount: _readInt(f, 'amount'),
      categoryId: _readStr(f, 'categoryId', 'belanja'),
      date: _readTs(f, 'date'),
      note: _readStr(f, 'note'),
      merchant: _readStr(f, 'merchant'),
      addedByUid: _readStr(f, 'addedByUid'),
      addedByName: _readStr(f, 'addedByName', 'Pasangan'),
      addedByRole: _readStr(f, 'addedByRole', FamilyRoles.pribadi),
      createdAt: _readTs(f, 'createdAt'),
    );
  }

  static DebtRecord _debtFromDoc(Map<String, dynamic> doc) {
    final f = doc['fields'] as Map<String, dynamic>? ?? const {};
    final typeStr = _readStr(f, 'type', 'owe');
    final dueRaw = _readStr(f, 'dueDate');
    final paymentsRaw = _readStr(f, 'paymentsJson', '[]');
    List<DebtPayment> payments = const [];
    try {
      final decoded = jsonDecode(paymentsRaw) as List<dynamic>;
      payments = decoded
          .whereType<Map<String, dynamic>>()
          .map(DebtPayment.fromJson)
          .toList();
    } catch (_) {}

    return DebtRecord(
      id: _docId(doc),
      personName: _readStr(f, 'personName'),
      type: typeStr == 'owedToMe' ? DebtType.owedToMe : DebtType.owe,
      totalAmount: _readInt(f, 'totalAmount'),
      paidAmount: _readInt(f, 'paidAmount'),
      createdAt: _readTs(f, 'createdAt'),
      dueDate: dueRaw.isNotEmpty ? DateTime.tryParse(dueRaw) : null,
      note: _readStr(f, 'note'),
      payments: payments,
      addedByUid: _readStr(f, 'addedByUid'),
      addedByName: _readStr(f, 'addedByName', 'Pasangan'),
      addedByRole: _readStr(f, 'addedByRole', FamilyRoles.pribadi),
    );
  }

  static SavingsGoal _goalFromDoc(Map<String, dynamic> doc) {
    final f = doc['fields'] as Map<String, dynamic>? ?? const {};
    final targetRaw = _readStr(f, 'targetDate');
    final entriesRaw = _readStr(f, 'entriesJson', '[]');
    List<SavingsEntry> entries = const [];
    try {
      final decoded = jsonDecode(entriesRaw) as List<dynamic>;
      entries = decoded
          .whereType<Map<String, dynamic>>()
          .map(SavingsEntry.fromJson)
          .toList();
    } catch (_) {}

    return SavingsGoal(
      id: _docId(doc),
      name: _readStr(f, 'name'),
      targetAmount: _readInt(f, 'targetAmount'),
      savedAmount: _readInt(f, 'savedAmount'),
      iconId: _readStr(f, 'iconId', 'umum'),
      createdAt: _readTs(f, 'createdAt'),
      targetDate: targetRaw.isNotEmpty ? DateTime.tryParse(targetRaw) : null,
      note: _readStr(f, 'note'),
      entries: entries,
      addedByUid: _readStr(f, 'addedByUid'),
      addedByName: _readStr(f, 'addedByName', 'Pasangan'),
      addedByRole: _readStr(f, 'addedByRole', FamilyRoles.pribadi),
    );
  }
}
