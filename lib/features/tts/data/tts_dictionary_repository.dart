import 'tts_dictionary_database.dart';

class TtsDictionaryEntry {
  const TtsDictionaryEntry({
    required this.id,
    required this.surface,
    required this.reading,
  });

  final int id;
  final String surface;
  final String reading;
}

class TtsDictionaryRepository {
  final TtsDictionaryDatabase _database;

  TtsDictionaryRepository(this._database);

  /// Adds an entry. An empty [reading] is valid and means "do not read this
  /// surface aloud" — [applyDictionaryWithEntries] then drops the surface
  /// from the synthesis text. An empty [surface] is still rejected: it would
  /// match at every position in the text.
  Future<int> addEntry(String surface, String reading) async {
    if (surface.isEmpty) throw ArgumentError('surface must not be empty');
    final db = await _database.database;
    return db.insert('tts_dictionary', {
      'surface': surface,
      'reading': reading,
    });
  }

  Future<List<TtsDictionaryEntry>> getAllEntries() async {
    final db = await _database.database;
    final rows = await db.query('tts_dictionary', orderBy: 'id ASC');
    return rows
        .map(
          (row) => TtsDictionaryEntry(
            id: row['id'] as int,
            surface: row['surface'] as String,
            reading: row['reading'] as String,
          ),
        )
        .toList();
  }

  /// Returns all entries sorted by surface length descending (longest first).
  /// Use this when applying the dictionary to multiple texts to avoid repeated sorting.
  Future<List<TtsDictionaryEntry>> getEntriesSortedByLength() async {
    final db = await _database.database;
    final rows = await db.query(
      'tts_dictionary',
      orderBy: 'LENGTH(surface) DESC, id ASC',
    );
    return rows
        .map(
          (row) => TtsDictionaryEntry(
            id: row['id'] as int,
            surface: row['surface'] as String,
            reading: row['reading'] as String,
          ),
        )
        .toList();
  }

  /// Updates an entry. As with [addEntry], an empty [reading] expresses
  /// "do not read this surface aloud"; an empty [surface] is rejected.
  Future<void> updateEntry(int id, String surface, String reading) async {
    if (surface.isEmpty) throw ArgumentError('surface must not be empty');
    final db = await _database.database;
    await db.update(
      'tts_dictionary',
      {'surface': surface, 'reading': reading},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteEntry(int id) async {
    final db = await _database.database;
    await db.delete('tts_dictionary', where: 'id = ?', whereArgs: [id]);
  }

  /// Apply dictionary substitutions to [text].
  ///
  /// Entries are matched longest-surface-first to prevent shorter entries
  /// from shadowing longer ones (e.g. "山田" should not match before "山田太郎").
  ///
  /// For batch use (e.g. multiple segments), prefer pre-loading entries once
  /// via [getEntriesSortedByLength] and calling [applyDictionaryWithEntries]
  /// to avoid repeated DB queries.
  Future<String> applyDictionary(String text) async {
    final entries = await getEntriesSortedByLength();
    return applyDictionaryWithEntries(entries, text);
  }

  /// The characters Irodori v5 reads as the edges of a tag: `[...]` and
  /// `<...>`. The full-width forms count too, since speech.cpp turns them into
  /// the half-width ones (NFKC) after it has picked out the tags, and the
  /// model then sees a tag.
  static const _textTagBrackets = {'[', ']', '<', '>', '［', '］', '＜', '＞'};

  /// [text] without the characters that make a tag for Irodori v5, so the
  /// novel's own brackets are read as words rather than followed as
  /// directions (irodori-v5-speech-cpp design D6).
  static String stripTextTagBrackets(String text) =>
      text.split('').where((c) => !_textTagBrackets.contains(c)).join();

  /// The text to speak for a segment made from the novel's text: its tag
  /// brackets taken out when [stripTextTags] (the engine reads tags), then
  /// the dictionary applied. Stripping first leaves a tag that a dictionary
  /// reading adds, so a reading can direct v5.
  static String prepareSpeechText(
    List<TtsDictionaryEntry> entries,
    String text, {
    required bool stripTextTags,
  }) => applyDictionaryWithEntries(
    entries,
    stripTextTags ? stripTextTagBrackets(text) : text,
  );

  /// Apply dictionary substitutions using pre-loaded [entries] (sync).
  ///
  /// [entries] must already be sorted by surface length descending.
  static String applyDictionaryWithEntries(
    List<TtsDictionaryEntry> entries,
    String text,
  ) {
    if (entries.isEmpty) return text;

    final buffer = StringBuffer();
    int i = 0;
    while (i < text.length) {
      bool matched = false;
      for (final entry in entries) {
        final surface = entry.surface;
        if (surface.isEmpty) continue;
        if (i + surface.length <= text.length && text.startsWith(surface, i)) {
          buffer.write(entry.reading);
          i += surface.length;
          matched = true;
          break;
        }
      }
      if (!matched) {
        buffer.writeCharCode(text.codeUnitAt(i));
        i++;
      }
    }
    return buffer.toString();
  }
}
