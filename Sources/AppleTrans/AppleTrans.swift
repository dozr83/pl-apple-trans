// AppleTrans.swift -- thin library over Apple capabilities (loaded dynamically by MePlayer)
// Author: dozr83 (https://github.com/dozr83)
// ----------------------------------------------------------------------------
// Design boundary (differs from the old SwiftTrans):
//   * No plcore linkage: paths/SRT/explain/hard/familiar words/behavior matrix are all accessed by the caller (Rust app) directly.
//   * Holds no session state: no follow-up detection, no scenario decision, no ASS assembly.
//   * Exposes only two things: sentence/word-list machine translation, and in-sentence lemma/POS tagging.
// Synchronous C ABI: the caller runs it on a background thread; this library blocks inside until Apple's async work finishes (no callbacks, no polling).

import Foundation
import NaturalLanguage
#if canImport(Translation)
import Translation
#endif

private func writeJSON(_ data: Data, _ out: UnsafeMutablePointer<CChar>?, _ len: Int32) -> Int32 {
    guard let out else { return -3 }
    guard data.count < Int(len) else { return -2 }
    data.withUnsafeBytes { raw in
        guard let base = raw.baseAddress else { return }
        out.initialize(from: base.assumingMemoryBound(to: CChar.self), count: data.count)
    }
    out[data.count] = 0
    return 0
}

private func writeError(_ message: String, _ out: UnsafeMutablePointer<CChar>?, _ len: Int32) -> Int32 {
    let data = (try? JSONEncoder().encode(["error": message])) ?? Data("{}".utf8)
    return writeJSON(data, out, len)
}

// MARK: - Translation

private final class TranslateBox: @unchecked Sendable {
    var texts: [String] = []
}

/// at_translate(texts_json, out, len, timeout_ms) -> 0=success 1=partial/total failure -1=timeout -2=buffer too small -3=bad arguments
/// Input: JSON string array; output: JSON string array (same length as input, failed entries are empty strings)
@_cdecl("at_translate")
public func at_translate(
    _ textsJSON: UnsafePointer<CChar>?,
    _ out: UnsafeMutablePointer<CChar>?,
    _ len: Int32,
    _ timeoutMs: Int32
) -> Int32 {
    guard let textsJSON, len > 0 else { return -3 }
    let raw = String(cString: textsJSON)
    guard let data = raw.data(using: .utf8),
          let inputs = try? JSONDecoder().decode([String].self, from: data) else {
        _ = writeError("invalid json", out, len)
        return -3
    }

    let box = TranslateBox()
    let sem = DispatchSemaphore(value: 0)
    Task {
        #if canImport(Translation)
        let session = TranslationSession(
            installedSource: Locale.Language(identifier: "en"),
            target: Locale.Language(identifier: "zh-Hans"))
        var results: [String] = []
        for text in inputs {
            if text.isEmpty {
                results.append("")
                continue
            }
            let translated = (try? await session.translate(text).targetText) ?? ""
            results.append(translated)
        }
        box.texts = results
        #else
        box.texts = Array(repeating: "", count: inputs.count)
        #endif
        sem.signal()
    }

    let timeout = DispatchTime.now() + .milliseconds(Int(max(1, timeoutMs)))
    if sem.wait(timeout: timeout) == .timedOut {
        _ = writeError("timeout", out, len)
        return -1
    }

    guard let encoded = try? JSONEncoder().encode(box.texts) else {
        return writeError("encode failed", out, len)
    }
    let anySuccess = box.texts.contains { !$0.isEmpty }
    let rc = writeJSON(encoded, out, len)
    if rc == 0 && !anySuccess { return 1 }
    return rc
}

// MARK: - Lemma / POS

private struct TaggedWord: Codable {
    let word: String
    let lemma: String
    let pos: String
    /// Proper-name type: PersonalName / PlaceName / OrganizationName; empty for non-proper nouns
    let name: String
}

/// at_tag(sentence, tokens_json, out, len) -> 0=success -2=buffer too small -3=bad arguments
/// Input: original sentence + Rust tokenization result (so tokenization rules stay in one place); output: [{word, lemma, pos, name}]
/// name is the proper-name type (person/place/organization), empty for non-proper nouns
/// Tagging only, no familiar-word filtering (the familiar words list lives in plcore).
@_cdecl("at_tag")
public func at_tag(
    _ sentencePtr: UnsafePointer<CChar>?,
    _ tokensJSON: UnsafePointer<CChar>?,
    _ out: UnsafeMutablePointer<CChar>?,
    _ len: Int32
) -> Int32 {
    guard let sentencePtr, let tokensJSON, len > 0 else { return -3 }
    let sentence = String(cString: sentencePtr)
    let rawTokens = String(cString: tokensJSON)
    guard let data = rawTokens.data(using: .utf8),
          let tokens = try? JSONDecoder().decode([String].self, from: data) else {
        _ = writeError("invalid json", out, len)
        return -3
    }

    let tagger = NLTagger(tagSchemes: [.lemma, .lexicalClass, .nameType])
    tagger.string = sentence
    struct Tag {
        let range: Range<String.Index>
        let lemma: String
        let pos: String
        let name: String
    }
    var tags: [Tag] = []
    tagger.enumerateTags(in: sentence.startIndex..<sentence.endIndex,
                         unit: .word, scheme: .lexicalClass,
                         options: [.omitWhitespace, .omitPunctuation]) { tag, range in
        let pos = tag?.rawValue ?? ""
        let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?
            .rawValue.lowercased() ?? ""
        // Fetch the proper-name type (person/place/organization) in the same pass; no extra tokenization
        let name = tagger.tag(at: range.lowerBound, unit: .word, scheme: .nameType).0?
            .rawValue ?? ""
        tags.append(Tag(range: range, lemma: lemma, pos: pos, name: name))
        return true
    }

    var result: [TaggedWord] = []
    for word in tokens {
        // Locate the word in the original sentence (must not be adjacent to letters, to avoid substring hits) -- same as the old WordPicker
        var searchRange = sentence.startIndex..<sentence.endIndex
        var wordRange: Range<String.Index>?
        while let r = sentence.range(of: word, range: searchRange) {
            let beforeOK = r.lowerBound == sentence.startIndex
                || !sentence[sentence.index(before: r.lowerBound)].isLetter
            let afterOK = r.upperBound == sentence.endIndex
                || !sentence[r.upperBound].isLetter
            if beforeOK && afterOK {
                wordRange = r
                break
            }
            searchRange = r.upperBound..<sentence.endIndex
        }
        guard let range = wordRange else { continue }
        let tag = tags.first { $0.range.overlaps(range) }
        let lemma = (tag?.lemma.isEmpty == false) ? tag!.lemma : word.lowercased()
        let pos = tag?.pos == "OtherWord" ? "" : (tag?.pos ?? "")
        result.append(TaggedWord(word: word, lemma: lemma, pos: pos, name: tag?.name ?? ""))
    }

    guard let encoded = try? JSONEncoder().encode(result) else {
        return writeError("encode failed", out, len)
    }
    return writeJSON(encoded, out, len)
}
