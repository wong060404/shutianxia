import 'package:meta/meta.dart';

import '../models/audio_models.dart';

/// Curated pre-configured Chinese novel voice archetype mapped cleanly across
/// all three synthesis engines:
/// - **Offline Kokoro Neural (`sherpa_onnx`)** speaker ID (`kokoroSpeakerId`)
/// - **Cloud BYOK OpenAI-compatible** voice name (`cloudVoiceName`)
/// - **iOS System `AVSpeechSynthesizer`** relative rate & pitch tuning
@immutable
class VoicePreset {
  const VoicePreset({
    required this.id,
    required this.nameHant,
    required this.nameHans,
    required this.descHant,
    required this.descHans,
    required this.gender,
    required this.kokoroSpeakerId,
    required this.cloudVoiceName,
    required this.sampleLineHant,
    required this.sampleLineHans,
    this.defaultSpeed = 1.0,
    this.defaultPitch = 1.0,
  });

  final String id;
  final String nameHant;
  final String nameHans;
  final String descHant;
  final String descHans;
  final VoiceGender gender;

  /// Verified Chinese speaker index in `kokoro-int8-multi-lang-v1_1`:
  /// `3..57` = `zf_*` (Chinese female), `58..102` = `zm_*` (Chinese male).
  final int kokoroSpeakerId;

  /// OpenAI `/audio/speech` standard preset name (also auto-mapped for
  /// SiliconFlow / Qwen providers when needed).
  final String cloudVoiceName;
  final String sampleLineHant;
  final String sampleLineHans;
  final double defaultSpeed;
  final double defaultPitch;

  String displayName(bool preferTraditional) =>
      preferTraditional ? nameHant : nameHans;

  String description(bool preferTraditional) =>
      preferTraditional ? descHant : descHans;

  String sampleLine(bool preferTraditional) =>
      preferTraditional ? sampleLineHant : sampleLineHans;

  VoiceRole toVoiceRole({
    required String roleId,
    required String roleName,
    required VoiceRoleType type,
  }) {
    return VoiceRole(
      id: roleId,
      name: roleName,
      type: type,
      gender: gender,
      tone: nameHant,
      providerVoiceId: id,
      speed: defaultSpeed,
      pitch: defaultPitch,
    );
  }
}

/// Library of 8 curated novel voice archetypes shipped out of the box so every
/// imported book can immediately switch voices or cast multiple characters.
class VoicePresetCatalog {
  const VoicePresetCatalog._();

  static const String defaultNarratorId = 'narrator_warm_m';
  static const String defaultDialogueId = 'char_heroine_f';

  static const List<VoicePreset> presets = [
    VoicePreset(
      id: 'narrator_warm_m',
      nameHant: '說書先生（沉穩）',
      nameHans: '说书先生（沉稳）',
      descHant: '渾厚舒緩，適合武俠、歷史與長篇旁白',
      descHans: '浑厚舒缓，适合武侠、历史与长篇旁白',
      gender: VoiceGender.male,
      kokoroSpeakerId: 60,
      cloudVoiceName: 'onyx',
      sampleLineHant: '滾滾長江東逝水，浪花淘盡英雄。',
      sampleLineHans: '滚滚长江东逝水，浪花淘尽英雄。',
      defaultSpeed: 1.0,
      defaultPitch: 0.96,
    ),
    VoicePreset(
      id: 'narrator_gentle_f',
      nameHant: '溫潤女聲（旁白）',
      nameHans: '温润女声（旁白）',
      descHant: '清雅平實，適合言情、散文與細膩敘事',
      descHans: '清雅平实，适合言情、散文与细腻叙事',
      gender: VoiceGender.female,
      kokoroSpeakerId: 3,
      cloudVoiceName: 'nova',
      sampleLineHant: '青山依舊在，幾度夕陽紅，細雨微風聽故事。',
      sampleLineHans: '青山依旧在，几度夕阳红，细雨微风听故事。',
      defaultSpeed: 1.0,
      defaultPitch: 1.02,
    ),
    VoicePreset(
      id: 'char_hero_m',
      nameHant: '熱血青年',
      nameHans: '热血青年',
      descHant: '朗朗清澈，適合主角少年、江湖俠客對話',
      descHans: '朗朗清澈，适合主角少年、江湖侠客对话',
      gender: VoiceGender.male,
      kokoroSpeakerId: 64,
      cloudVoiceName: 'echo',
      sampleLineHant: '前方縱有千重關山，我也定要闖上一闖！',
      sampleLineHans: '前方纵有千重关山，我也定要闯上一闯！',
      defaultSpeed: 1.04,
      defaultPitch: 1.04,
    ),
    VoicePreset(
      id: 'char_heroine_f',
      nameHant: '清甜少女',
      nameHans: '清甜少女',
      descHant: '靈動柔和，適合女主角與輕快少女對話',
      descHans: '灵动柔和，适合女主角与轻快少女对话',
      gender: VoiceGender.female,
      kokoroSpeakerId: 8,
      cloudVoiceName: 'shimmer',
      sampleLineHant: '師兄你走慢些，這山道上的霧氣才剛散開呢！',
      sampleLineHans: '师兄你走慢些，这山道上的雾气才刚散开呢！',
      defaultSpeed: 1.04,
      defaultPitch: 1.08,
    ),
    VoicePreset(
      id: 'char_cool_m',
      nameHant: '冷峻公子',
      nameHans: '冷峻公子',
      descHant: '冷冽低沉，適合高冷仙尊、權謀男角',
      descHans: '冷冽低沉，适合高冷仙尊、权谋男角',
      gender: VoiceGender.male,
      kokoroSpeakerId: 70,
      cloudVoiceName: 'ash',
      sampleLineHant: '人心莫測，唯有手中長劍從不欺人。',
      sampleLineHans: '人心莫测，唯有手中长剑从不欺人。',
      defaultSpeed: 0.96,
      defaultPitch: 0.92,
    ),
    VoicePreset(
      id: 'char_mature_f',
      nameHant: '端莊御姐',
      nameHans: '端庄御姐',
      descHant: '從容篤定，適合師尊、皇后與知性女角',
      descHans: '从容笃定，适合师尊、皇后与知性女角',
      gender: VoiceGender.female,
      kokoroSpeakerId: 16,
      cloudVoiceName: 'coral',
      sampleLineHant: '既已踏入此局，便容不得半步退縮。',
      sampleLineHans: '既已踏入此局，便容不得半步退缩。',
      defaultSpeed: 0.96,
      defaultPitch: 0.97,
    ),
    VoicePreset(
      id: 'char_elder_m',
      nameHant: '慈祥長者',
      nameHans: '慈祥长者',
      descHant: '蒼勁厚實，適合師父、掌門與古籍前輩',
      descHans: '苍劲厚实，适合师父、掌门与古籍前辈',
      gender: VoiceGender.male,
      kokoroSpeakerId: 82,
      cloudVoiceName: 'sage',
      sampleLineHant: '莫問前程幾何，但行好事，靜候花開。',
      sampleLineHans: '莫问前程几何，但行好事，静候花开。',
      defaultSpeed: 0.92,
      defaultPitch: 0.88,
    ),
    VoicePreset(
      id: 'char_lively_f',
      nameHant: '靈動配角',
      nameHans: '灵动配角',
      descHant: '脆亮活潑，適合古靈精怪與群像配角',
      descHans: '脆亮活泼，适合古灵精怪与群像配角',
      gender: VoiceGender.female,
      kokoroSpeakerId: 24,
      cloudVoiceName: 'alloy',
      sampleLineHant: '嘿嘿，這樁秘密可只有咱們兩人知道喔！',
      sampleLineHans: '嘿嘿，这桩秘密可只有咱们两人知道喔！',
      defaultSpeed: 1.07,
      defaultPitch: 1.12,
    ),
  ];

  static VoicePreset byId(String? id) {
    if (id != null) {
      for (final preset in presets) {
        if (preset.id == id) {
          return preset;
        }
      }
    }
    return presets.first;
  }

  /// Resolves the best matching preset for a [VoiceRole].
  static VoicePreset resolveForRole(VoiceRole role) {
    if (role.providerVoiceId != null && role.providerVoiceId!.isNotEmpty) {
      for (final preset in presets) {
        if (preset.id == role.providerVoiceId) {
          return preset;
        }
      }
    }
    if (role.type == VoiceRoleType.narrator) {
      return byId(defaultNarratorId);
    }
    return switch (role.gender) {
      VoiceGender.male => byId('char_hero_m'),
      VoiceGender.female => byId(defaultDialogueId),
      _ => byId(defaultDialogueId),
    };
  }

  /// Creates a sensible default book cast given optional preferred narrator
  /// and dialogue preset IDs.
  static AudiobookCast buildBookCast({
    String narratorPresetId = defaultNarratorId,
    String dialoguePresetId = defaultDialogueId,
    bool preferTraditional = true,
  }) {
    final narratorPreset = byId(narratorPresetId);
    final dialoguePreset = byId(dialoguePresetId);
    return AudiobookCast(
      narratorRoleId: 'narrator',
      roles: [
        narratorPreset.toVoiceRole(
          roleId: 'narrator',
          roleName: preferTraditional ? '旁白主講' : '旁白主讲',
          type: VoiceRoleType.narrator,
        ),
        dialoguePreset.toVoiceRole(
          roleId: 'dialogue_character',
          roleName: preferTraditional ? '角色對話' : '角色对话',
          type: VoiceRoleType.character,
        ),
      ],
    );
  }

  /// Deterministically picks a distinct preset for an AI-discovered character
  /// based on inferred gender and discovery order.
  static VoicePreset pickPresetForCharacter({
    required VoiceGender gender,
    required int characterOrdinal,
  }) {
    final pool = switch (gender) {
      VoiceGender.male => const [
        'char_hero_m',
        'char_cool_m',
        'char_elder_m',
        'narrator_warm_m',
      ],
      _ => const [
        'char_heroine_f',
        'char_mature_f',
        'char_lively_f',
        'narrator_gentle_f',
      ],
    };
    return byId(pool[characterOrdinal % pool.length]);
  }
}
