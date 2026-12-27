class ParsedReceipt {
  const ParsedReceipt({
    required this.rawText,
    this.amount,
    this.merchant,
    this.date,
    this.suggestedCategoryId = 'belanja',
  });

  final String rawText;
  final int? amount;
  final String? merchant;
  final DateTime? date;
  final String suggestedCategoryId;

  bool get hasUsableData => (amount ?? 0) > 0;
}

class ReceiptParser {
  static final RegExp _totalKeyword = RegExp(
    r'\b(grand\s*total|total\s*bayar|total\s*belanja|total\s*tagihan|jumlah\s*bayar|net\s*total|total|dibayar|qris|tunai|debit|kredit|bayar)\b',
    caseSensitive: false,
  );

  static final RegExp _ignoreLineKeyword = RegExp(
    r'\b(kembalian|kembali|change|npwp|telp|tel\.|hp|wa|struk|no\.?\s*transaksi|kasir|pos|member|poin|point|hemat|diskon|disc|ppn|pajak|tax|qty|pcs|item|items)\b',
    caseSensitive: false,
  );

  static final RegExp _moneyPattern = RegExp(
    r'(?:rp\.?\s*|idr\s*)?(\d{1,3}(?:[.,]\d{3})+|\d{4,9})(?:[.,]\d{2})?(?!\d)',
    caseSensitive: false,
  );

  static final RegExp _dateSlashPattern = RegExp(
    r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})\b',
  );

  static final RegExp _dateWordPattern = RegExp(
    r'\b(\d{1,2})\s+(jan|feb|mar|apr|mei|may|jun|jul|agu|aug|sep|okt|oct|nov|des|dec)[a-z]*\s+(\d{2,4})\b',
    caseSensitive: false,
  );

  static ParsedReceipt parse(String rawText) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final merchant = _extractMerchant(lines);
    final amount = _extractTotalAmount(lines);
    final date = _extractDate(rawText);
    final categoryId = _guessCategory(rawText, merchant);

    return ParsedReceipt(
      rawText: rawText,
      amount: amount,
      merchant: merchant,
      date: date,
      suggestedCategoryId: categoryId,
    );
  }

  static String? _extractMerchant(List<String> lines) {
    final skipTop = RegExp(
      r'^(pt\.?\s|cv\.?\s|jl\.?\s|jalan\s|telp|npwp|\d+[\s/\-.:]+|struk|nota|receipt|bukti|transaksi|terima\s+kasih|selamat\s+datang)',
      caseSensitive: false,
    );
    for (final line in lines.take(6)) {
      final cleaned = line.replaceAll(RegExp(r'[=*#_~]+'), '').trim();
      if (cleaned.length < 3 || cleaned.length > 48) continue;
      if (!RegExp(r'[a-zA-Z]{2,}').hasMatch(cleaned)) continue;
      if (skipTop.hasMatch(cleaned)) continue;
      return cleaned;
    }
    for (final line in lines.take(4)) {
      final cleaned = line.replaceAll(RegExp(r'[=*#_~]+'), '').trim();
      if (cleaned.length >= 3 && RegExp(r'[a-zA-Z]{2,}').hasMatch(cleaned)) {
        return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
      }
    }
    return null;
  }

  static int? _extractTotalAmount(List<String> lines) {
    int? bestKeywordAmount;
    int bestPriority = -1;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (_ignoreLineKeyword.hasMatch(line) &&
          !RegExp(r'\b(grand\s*total|total\s*bayar|total\s*belanja)\b',
                  caseSensitive: false)
              .hasMatch(line)) {
        continue;
      }

      if (_totalKeyword.hasMatch(line)) {
        final lower = line.toLowerCase();
        int priority = 1;
        if (lower.contains('grand total') ||
            lower.contains('total bayar') ||
            lower.contains('total belanja') ||
            lower.contains('jumlah bayar')) {
          priority = 4;
        } else if (RegExp(r'\btotal\b').hasMatch(lower) &&
            !lower.contains('sub')) {
          priority = 3;
        } else if (lower.contains('qris') || lower.contains('dibayar')) {
          priority = 2;
        }

        // Check numbers on same line, or next line if total label stands alone
        List<int> nums = _extractNumbersFromLine(line);
        if (nums.isEmpty && i + 1 < lines.length) {
          nums = _extractNumbersFromLine(lines[i + 1]);
        }

        if (nums.isNotEmpty) {
          final candidate = nums.last;
          if (priority > bestPriority ||
              (priority == bestPriority &&
                  (bestKeywordAmount == null || candidate >= bestKeywordAmount))) {
            bestPriority = priority;
            bestKeywordAmount = candidate;
          }
        }
      }
    }

    if (bestKeywordAmount != null && bestKeywordAmount > 0) {
      return bestKeywordAmount;
    }

    // Fallback: largest plausible Rupiah number in the receipt
    int? maxAmount;
    for (final line in lines) {
      if (_ignoreLineKeyword.hasMatch(line)) continue;
      for (final val in _extractNumbersFromLine(line)) {
        if (maxAmount == null || val > maxAmount) {
          maxAmount = val;
        }
      }
    }
    return maxAmount;
  }

  static List<int> _extractNumbersFromLine(String line) {
    // Strip dates and clock times so they are never mistaken for prices
    final sanitized = line
        .replaceAll(RegExp(r'\b\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}\b'), ' ')
        .replaceAll(RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b'), ' ');

    final results = <int>[];
    for (final match in _moneyPattern.allMatches(sanitized)) {
      final raw = match.group(1);
      if (raw == null) continue;
      final digits = raw.replaceAll(RegExp(r'[.,]'), '');
      final value = int.tryParse(digits);
      if (value == null) continue;
      // Plausible Indonesian transaction amount: Rp 500 .. Rp 500.000.000
      if (value >= 500 && value <= 500000000) {
        results.add(value);
      }
    }
    return results;
  }

  static DateTime? _extractDate(String rawText) {
    final slash = _dateSlashPattern.firstMatch(rawText);
    if (slash != null) {
      final d = int.tryParse(slash.group(1)!) ?? 0;
      final m = int.tryParse(slash.group(2)!) ?? 0;
      var y = int.tryParse(slash.group(3)!) ?? 0;
      if (y < 100) y += 2000;
      if (y >= 2020 && y <= 2035 && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return DateTime(y, m, d);
      }
    }

    final word = _dateWordPattern.firstMatch(rawText);
    if (word != null) {
      final d = int.tryParse(word.group(1)!) ?? 0;
      final mon = word.group(2)!.toLowerCase();
      var y = int.tryParse(word.group(3)!) ?? 0;
      if (y < 100) y += 2000;
      const monthMap = {
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'mei': 5,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'agu': 8,
        'aug': 8,
        'sep': 9,
        'okt': 10,
        'oct': 10,
        'nov': 11,
        'des': 12,
        'dec': 12,
      };
      final m = monthMap[mon] ?? 0;
      if (y >= 2020 && y <= 2035 && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return DateTime(y, m, d);
      }
    }

    return null;
  }

  static String _guessCategory(String rawText, String? merchant) {
    final merchantOnly = (merchant ?? '').toLowerCase();
    final merchantGuess = _matchCategory(merchantOnly);
    if (merchantGuess != null) return merchantGuess;

    return _matchCategory(rawText.toLowerCase()) ?? 'belanja';
  }

  static String? _matchCategory(String text) {
    if (text.isEmpty) return null;

    if (RegExp(
      r'\b(indomaret|alfamart|alfamidi|superindo|hypermart|transmart|lottemart|familymart|lawson|tokopedia|shopee|lazada|blibli|uniqlo|miniso|mr\.?\s*diy|pasar|swalayan|minimarket)\b',
    ).hasMatch(text)) {
      return 'belanja';
    }
    if (RegExp(
      r'\b(pertamina|shell|bp|vivo|spbu|bensin|pertalite|pertamax|solar|parkir|tol|gojek|grab|maxim|bluebird|kai|kereta|transjakarta|mrt|lrt|bengkel|oli)\b',
    ).hasMatch(text)) {
      return 'transport';
    }
    if (RegExp(
      r'\b(apotek|apotik|kimia farma|k24|guardian|watsons|klinik|rumah sakit|rs\.|dokter|obat|vitamin|halodoc)\b',
    ).hasMatch(text)) {
      return 'kesehatan';
    }
    if (RegExp(
      r'\b(pln|listrik|token|pdam|indihome|biznet|telkomsel|indosat|xl|tri|smartfren|pulsa|paket data|bpjs|wifi|internet)\b',
    ).hasMatch(text)) {
      return 'tagihan';
    }
    if (RegExp(
      r'\b(xxi|cgv|cinepolis|bioskop|netflix|spotify|youtube|game|steam|tiket|wisata|kolam|karaoke)\b',
    ).hasMatch(text)) {
      return 'hiburan';
    }
    if (RegExp(
      r'\b(kopi|coffee|cafe|kafe|resto|restoran|warung|warteg|bakso|mie|ayam|soto|sate|nasi|burger|pizza|bakery|roti|teh|boba|mixue|starbucks|kfc|mcd|hokben|solaria|gofood|grabfood|shopeefood|makan|minum)\b',
    ).hasMatch(text)) {
      return 'makan';
    }
    return null;
  }
}
