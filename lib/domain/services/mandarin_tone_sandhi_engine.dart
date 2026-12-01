import 'package:meta/meta.dart';

/// A single Chinese character with its resolved pinyin base (e.g. `yi`, `xie`,
/// `hang`), tone (`1..5`, where `5` is neutral tone), and word segmentation
/// metadata used by [MandarinToneSandhiEngine].
@immutable
class MandarinSyllable {
  const MandarinSyllable({
    required this.char,
    required this.pinyinBase,
    required this.tone,
    this.wordIndex = 0,
    this.indexInWord = 0,
    this.wordLength = 1,
    this.isFromNeuralDisambiguator = false,
  });

  final String char;

  /// Lowercase Mandarin pinyin without tone digit (e.g. `yi`, `bu`, `xie`, `lv`).
  final String pinyinBase;

  /// Mandarin lexical/surface tone: `1`, `2`, `3`, `4`, or `5` (neutral).
  final int tone;

  /// Index of the segmented word this character belongs to within the clause.
  final int wordIndex;

  /// Zero-based position of this character inside its segmented word.
  final int indexInWord;

  /// Total character length of the segmented word containing this character.
  final int wordLength;

  /// Whether [pinyinBase]/[tone] was predicted by a neural G2P model (`g2pW`).
  final bool isFromNeuralDisambiguator;

  String get pinyinWithTone => '$pinyinBase$tone';

  MandarinSyllable copyWith({
    String? char,
    String? pinyinBase,
    int? tone,
    int? wordIndex,
    int? indexInWord,
    int? wordLength,
    bool? isFromNeuralDisambiguator,
  }) {
    return MandarinSyllable(
      char: char ?? this.char,
      pinyinBase: pinyinBase ?? this.pinyinBase,
      tone: tone ?? this.tone,
      wordIndex: wordIndex ?? this.wordIndex,
      indexInWord: indexInWord ?? this.indexInWord,
      wordLength: wordLength ?? this.wordLength,
      isFromNeuralDisambiguator:
          isFromNeuralDisambiguator ?? this.isFromNeuralDisambiguator,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MandarinSyllable &&
        other.char == char &&
        other.pinyinBase == pinyinBase &&
        other.tone == tone &&
        other.wordIndex == wordIndex &&
        other.indexInWord == indexInWord &&
        other.wordLength == wordLength;
  }

  @override
  int get hashCode =>
      Object.hash(char, pinyinBase, tone, wordIndex, indexInWord, wordLength);

  @override
  String toString() => '$char($pinyinBase$tone)';
}

/// Pure-Dart Mandarin Putonghua context-aware tone sandhi & fallback polyphone
/// disambiguation engine for offline Kokoro v1.1 TTS.
///
/// Applies standard Putonghua phonological rules in linguistic order:
/// 1. High-frequency novel polyphone context resolution (when neural `g2pW` is
///    unavailable or skipped).
/// 2. Grammatical neutral tones & AA verb/kinship reduplication.
/// 3. 「一」 tone sandhi (ordinal/counting/clause-final -> 1, X一X -> 5,
///    before 4th tone -> 2, before 1st/2nd/3rd tone -> 4).
/// 4. 「不」 tone sandhi (A不A & V不C potential complements -> 5, before 4th
///    tone -> 2, otherwise -> 4).
/// 5. Third-tone sandhi (`3+3 -> 2+3`) respecting word/prosodic boundaries.
class MandarinToneSandhiEngine {
  const MandarinToneSandhiEngine._();

  static const Set<String> _chineseDigits = {
    '零',
    '〇',
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '七',
    '八',
    '九',
    '十',
  };

  /// Prefixes immediately before `一` that keep `一` in its citation 1st tone.
  static const Set<String> _yiKeepTone1Prev = {
    '第',
    '初',
    '唯',
    '统',
    '专',
    '单',
    '万',
    '十',
    '廿',
    '卅',
    '之',
    '不',
    '如',
    '合',
    '归',
    '逐',
    '百',
    '千',
    '零',
    '〇',
    '某',
    '另',
    '其',
    '又',
    '无',
  };

  /// Suffixes immediately after `一` that denote ordinals/dates/labels (`yi1`).
  static const Set<String> _yiKeepTone1Next = {'月', '号', '楼', '班', '级', '世'};

  /// Two-character words where `一` keeps 1st tone despite following 1/2/3/4.
  static const Set<String> _yiKeepTone1Words = {
    '第一',
    '初一',
    '唯一',
    '统一',
    '专一',
    '单一',
    '万一',
    '十一',
    '之一',
    '如一',
    '合一',
    '归一',
    '逐一',
    '一月',
    '一号',
    '一楼',
    '一班',
    '一级',
    '一世',
    '一二',
    '一三',
    '一四',
    '一五',
    '一六',
    '一七',
    '一八',
    '一九',
  };

  /// Common V-不-C potential complement three-character patterns where `不` is
  /// pronounced with neutral tone (`bu5`).
  static const Set<String> _buNeutralPatterns = {
    '看不见',
    '看不清',
    '看不起',
    '看不懂',
    '看不出',
    '看不惯',
    '看不上',
    '看不下',
    '听不见',
    '听不清',
    '听不懂',
    '听不出',
    '买不起',
    '走不动',
    '来不及',
    '对不起',
    '受不了',
    '忘不了',
    '少不了',
    '免不了',
    '说不定',
    '说不清',
    '说不出',
    '顾不上',
    '赶不上',
    '算不上',
    '称不上',
    '谈不上',
    '用不着',
    '犯不着',
    '睡不着',
    '找不着',
    '够不着',
    '拿不动',
    '站不住',
    '忍不住',
    '靠不住',
    '挡不住',
    '拦不住',
    '藏不住',
    '藏不了',
    '信不过',
    '过不去',
    '差不多',
    '怪不得',
    '恨不得',
    '舍不得',
    '了不得',
    '要不得',
    '算不得',
    '急不得',
    '大不了',
    '逃不掉',
    '跑不掉',
    '脱不开',
    '离不开',
    '放不下',
    '坐不住',
    '吃不下',
    '撑不住',
    '想不到',
    '想不通',
    '猜不到',
    '做不到',
    '办不到',
    '回不去',
    '进不去',
    '出不去',
    '上不去',
    '下不来',
  };

  /// Common AA reduplicated verbs & kinship terms whose second syllable is
  /// pronounced with neutral tone (`5`).
  static const Set<String> _reduplicatedNeutralChars = {
    // Verbs
    '看',
    '听',
    '想',
    '走',
    '试',
    '说',
    '问',
    '笑',
    '坐',
    '等',
    '找',
    '写',
    '读',
    '聊',
    '摸',
    '拍',
    '摇',
    '点',
    '转',
    '歇',
    '尝',
    '闻',
    '瞧',
    '逛',
    '玩',
    '谈',
    '碰',
    '擦',
    '洗',
    '扫',
    '查',
    '算',
    '猜',
    '数',
    // Kinship
    '妈',
    '爸',
    '哥',
    '姐',
    '妹',
    '弟',
    '爷',
    '奶',
    '姥',
    '叔',
    '姑',
    '舅',
    '嫂',
    '宝',
  };

  /// Sentence-final or structural particles that are neutral tone (`5`) when
  /// standing as single-character function words.
  static const Set<String> _alwaysNeutralParticles = {
    '吗',
    '呢',
    '吧',
    '嘛',
    '啊',
    '呀',
    '哇',
    '哪',
    '啦',
    '哩',
    '咧',
    '咯',
    '呦',
    '哟',
    '们',
  };

  /// Multi-character lexical words where `的/地/得/了/着/过` keep their full
  /// lexical tone rather than neutralizing.
  static const Set<String> _preserveFullToneParticleWords = {
    '目的',
    '的确',
    '的士',
    '土地',
    '地方',
    '地面',
    '地球',
    '地下',
    '地上',
    '地点',
    '地址',
    '地区',
    '地图',
    '地步',
    '地位',
    '地狱',
    '天地',
    '大地',
    '本地',
    '当地',
    '各地',
    '原地',
    '实地',
    '草地',
    '空地',
    '阵地',
    '领地',
    '营地',
    '圣地',
    '禁地',
    '死地',
    '绝地',
    '得到',
    '得意',
    '得以',
    '得出',
    '得知',
    '得罪',
    '得失',
    '得分',
    '得手',
    '得救',
    '得胜',
    '获得',
    '取得',
    '赢得',
    '心得',
    '难得',
    '值得',
    '懂得',
    '记得',
    '觉得',
    '使得',
    '显得',
    '免得',
    '省得',
    '怪不得',
    '舍不得',
    '恨不得',
    '了解',
    '了结',
    '了断',
    '了却',
    '了不起',
    '了不得',
    '了无',
    '了然',
    '明了',
    '完了',
    '受不了',
    '忘不了',
    '少不了',
    '免不了',
    '大不了',
    '着急',
    '着火',
    '着凉',
    '着迷',
    '着魔',
    '着慌',
    '着落',
    '着陆',
    '着装',
    '着重',
    '着手',
    '着眼',
    '着想',
    '着笔',
    '着墨',
    '着实',
    '穿着',
    '衣着',
    '沉着',
    '执着',
    '附着',
    '粘着',
    '过去',
    '过来',
    '经过',
    '通过',
    '超过',
    '度过',
    '渡过',
    '不过',
    '过错',
    '过失',
    '过分',
    '过于',
    '过年',
    '过节',
    '过程',
    '过敏',
    '过滤',
    '过奖',
    '过问',
    '过目',
    '过瘾',
    '难过',
    '好过',
    '错过了',
  };

  /// Curated fallback phrase overrides for high-frequency Chinese novel
  /// polyphones when neural `g2pW` is unavailable.
  ///
  /// Keys are simplified phrases; values are per-character `pinyin + tone`
  /// lists (pre-sandhi citation tones so tone sandhi still runs cleanly).
  static const Map<String, List<String>> fallbackPolyphonePhrases = {
    // 行 (hang2 vs xing2)
    '银行': ['yin2', 'hang2'],
    '行长': ['hang2', 'zhang3'],
    '银行行长': ['yin2', 'hang2', 'hang2', 'zhang3'],
    '行业': ['hang2', 'ye4'],
    '同行': ['tong2', 'hang2'],
    '内行': ['nei4', 'hang2'],
    '外行': ['wai4', 'hang2'],
    '商行': ['shang1', 'hang2'],
    '票行': ['piao4', 'hang2'],
    '镖行': ['biao1', 'hang2'],
    '一行人': ['yi4', 'xing2', 'ren2'],
    '行走': ['xing2', 'zou3'],
    '行动': ['xing2', 'dong4'],
    '行为': ['xing2', 'wei2'],
    '行李': ['xing2', 'li3'],
    '行踪': ['xing2', 'zong1'],
    '行礼': ['xing2', 'li3'],
    '修行': ['xiu1', 'xing2'],
    '不行': ['bu4', 'xing2'],
    // 长 (zhang3 vs chang2)
    '长大': ['zhang3', 'da4'],
    '成长': ['cheng2', 'zhang3'],
    '长辈': ['zhang3', 'bei4'],
    '长老': ['zhang3', 'lao3'],
    '长官': ['zhang3', 'guan1'],
    '长子': ['zhang3', 'zi3'],
    '长女': ['zhang3', 'nv3'],
    '长兄': ['zhang3', 'xiong1'],
    '生长': ['sheng1', 'zhang3'],
    '滋长': ['zi1', 'zhang3'],
    '家长': ['jia1', 'zhang3'],
    '族长': ['zu2', 'zhang3'],
    '村长': ['cun1', 'zhang3'],
    '掌门长老': ['zhang3', 'men2', 'zhang3', 'lao3'],
    '长剑': ['chang2', 'jian4'],
    '长枪': ['chang2', 'qiang1'],
    '长袍': ['chang2', 'pao2'],
    '长发': ['chang2', 'fa4'],
    '长叹': ['chang2', 'tan4'],
    '长久': ['chang2', 'jiu3'],
    '长度': ['chang2', 'du4'],
    // 重 (chong2 vs zhong4)
    '重新': ['chong2', 'xin1'],
    '重复': ['chong2', 'fu4'],
    '重叠': ['chong2', 'die2'],
    '重逢': ['chong2', 'feng2'],
    '重聚': ['chong2', 'ju4'],
    '重生': ['chong2', 'sheng1'],
    '重建': ['chong2', 'jian4'],
    '重演': ['chong2', 'yan3'],
    '重重': ['chong2', 'chong2'],
    '千重': ['qian1', 'chong2'],
    '万重': ['wan4', 'chong2'],
    '重要': ['zhong4', 'yao4'],
    '沉重': ['chen2', 'zhong4'],
    '稳重': ['wen3', 'zhong4'],
    '尊重': ['zun1', 'zhong4'],
    '郑重': ['zheng4', 'zhong4'],
    '重伤': ['zhong4', 'shang1'],
    '重量': ['zhong4', 'liang4'],
    // 还 (huan2 vs hai2)
    '归还': ['gui1', 'huan2'],
    '偿还': ['chang2', 'huan2'],
    '交还': ['jiao1', 'huan2'],
    '退还': ['tui4', 'huan2'],
    '还手': ['huan2', 'shou3'],
    '还击': ['huan2', 'ji1'],
    '还债': ['huan2', 'zhai4'],
    '还钱': ['huan2', 'qian2'],
    '还给': ['huan2', 'gei3'],
    '还原': ['huan2', 'yuan2'],
    '生还': ['sheng1', 'huan2'],
    '往还': ['wang3', 'huan2'],
    '还是': ['hai2', 'shi4'],
    '还有': ['hai2', 'you3'],
    '还要': ['hai2', 'yao4'],
    '还没': ['hai2', 'mei2'],
    '还在': ['hai2', 'zai4'],
    '还能': ['hai2', 'neng2'],
    '还好': ['hai2', 'hao3'],
    // 觉 (jiao4 vs jue2)
    '睡觉': ['shui4', 'jiao4'],
    '午觉': ['wu3', 'jiao4'],
    '懒觉': ['lan3', 'jiao4'],
    '一觉': ['yi1', 'jiao4'],
    '觉得': ['jue2', 'de5'],
    '感觉': ['gan3', 'jue2'],
    '察觉': ['cha2', 'jue2'],
    '发觉': ['fa1', 'jue2'],
    '觉醒': ['jue2', 'xing3'],
    '直觉': ['zhi2', 'jue2'],
    // 乐 (yue4 vs le4)
    '音乐': ['yin1', 'yue4'],
    '乐器': ['yue4', 'qi4'],
    '乐曲': ['yue4', 'qu3'],
    '乐声': ['yue4', 'sheng1'],
    '乐师': ['yue4', 'shi1'],
    '乐谱': ['yue4', 'pu3'],
    '奏乐': ['zou4', 'yue4'],
    '礼乐': ['li3', 'yue4'],
    '快乐': ['kuai4', 'le4'],
    '欢乐': ['huan1', 'le4'],
    '乐趣': ['le4', 'qu4'],
    '乐观': ['le4', 'guan1'],
    '乐意': ['le4', 'yi4'],
    // 发 (fa4 vs fa1)
    '头发': ['tou2', 'fa5'],
    '白发': ['bai2', 'fa4'],
    '黑发': ['hei1', 'fa4'],
    '青丝白发': ['qing1', 'si1', 'bai2', 'fa4'],
    '发丝': ['fa4', 'si1'],
    '发髻': ['fa4', 'ji4'],
    '发簪': ['fa4', 'zan1'],
    '束发': ['shu4', 'fa4'],
    '散发': ['san4', 'fa1'],
    '披头散发': ['pi1', 'tou2', 'san4', 'fa4'],
    '发现': ['fa1', 'xian4'],
    '发生': ['fa1', 'sheng1'],
    // 少 (shao4 vs shao3)
    '少年': ['shao4', 'nian2'],
    '少女': ['shao4', 'nv3'],
    '少爷': ['shao4', 'ye5'],
    '少主': ['shao4', 'zhu3'],
    '少侠': ['shao4', 'xia2'],
    '少帅': ['shao4', 'shuai4'],
    '少将': ['shao4', 'jiang4'],
    '少校': ['shao4', 'xiao4'],
    '少林': ['shao4', 'lin2'],
    '年少': ['nian2', 'shao4'],
    '多少': ['duo1', 'shao3'],
    '很少': ['hen3', 'shao3'],
    '减少': ['jian3', 'shao3'],
    // 只 (zhi1 vs zhi3)
    '一只': ['yi1', 'zhi1'],
    '两只': ['liang3', 'zhi1'],
    '三只': ['san1', 'zhi1'],
    '几只': ['ji3', 'zhi1'],
    '那只': ['na4', 'zhi1'],
    '这只': ['zhe4', 'zhi1'],
    '船只': ['chuan2', 'zhi1'],
    '只身': ['zhi1', 'shen1'],
    '只言片语': ['zhi1', 'yan2', 'pian4', 'yu3'],
    '只有': ['zhi3', 'you3'],
    '只是': ['zhi3', 'shi4'],
    '只能': ['zhi3', 'neng2'],
    '只要': ['zhi3', 'yao4'],
    '只好': ['zhi3', 'hao3'],
    '不过只': ['bu4', 'guo4', 'zhi3'],
    // 为 (wei4 vs wei2)
    '因为': ['yin1', 'wei4'],
    '为了': ['wei4', 'le5'],
    '为何': ['wei4', 'he2'],
    '为什么': ['wei4', 'shen2', 'me5'],
    '为难': ['wei2', 'nan2'],
    '成为': ['cheng2', 'wei2'],
    '作为': ['zuo4', 'wei2'],
    '认为': ['ren4', 'wei2'],
    '以为': ['yi3', 'wei2'],
    '修为': ['xiu1', 'wei2'],
    '人为': ['ren2', 'wei2'],
    '无为': ['wu2', 'wei2'],
    // 都 (du1 vs dou1)
    '首都': ['shou3', 'du1'],
    '都城': ['du1', 'cheng2'],
    '帝都': ['di4', 'du1'],
    '皇都': ['huang2', 'du1'],
    '京都': ['jing1', 'du1'],
    '国都': ['guo2', 'du1'],
    '古都': ['gu3', 'du1'],
    '都市': ['du1', 'shi4'],
    '成都': ['cheng2', 'du1'],
    '都是': ['dou1', 'shi4'],
    '都有': ['dou1', 'you3'],
    '都要': ['dou1', 'yao4'],
    // 没 (mo4 vs mei2)
    '淹没': ['yan1', 'mo4'],
    '沉没': ['chen2', 'mo4'],
    '没落': ['mo4', 'luo4'],
    '没收': ['mo4', 'shou1'],
    '埋没': ['mai2', 'mo4'],
    '出没': ['chu1', 'mo4'],
    '隐没': ['yin3', 'mo4'],
    '吞没': ['tun1', 'mo4'],
    '没有': ['mei2', 'you3'],
    '没事': ['mei2', 'shi4'],
    '没错': ['mei2', 'cuo4'],
    // 朝 (zhao1 vs chao2)
    '朝气': ['zhao1', 'qi4'],
    '朝阳': ['zhao1', 'yang2'],
    '朝霞': ['zhao1', 'xia2'],
    '朝夕': ['zhao1', 'xi1'],
    '朝露': ['zhao1', 'lu4'],
    '今朝': ['jin1', 'zhao1'],
    '一朝': ['yi1', 'zhao1'],
    '朝代': ['chao2', 'dai4'],
    '朝廷': ['chao2', 'ting2'],
    '朝堂': ['chao2', 'tang2'],
    '朝向': ['chao2', 'xiang4'],
    '朝着': ['chao2', 'zhe5'],
    // 传 (zhuan4 vs chuan2)
    '自传': ['zi4', 'zhuan4'],
    '传记': ['zhuan4', 'ji4'],
    '列传': ['lie4', 'zhuan4'],
    '外传': ['wai4', 'zhuan4'],
    '正传': ['zheng4', 'zhuan4'],
    '传说': ['chuan2', 'shuo1'],
    '传承': ['chuan2', 'cheng2'],
    '传递': ['chuan2', 'di4'],
    '传来': ['chuan2', 'lai2'],
    '传音': ['chuan2', 'yin1'],
    // 藏 (zang4 vs cang2)
    '西藏': ['xi1', 'zang4'],
    '宝藏': ['bao3', 'zang4'],
    '秘藏': ['mi4', 'zang4'],
    '藏经阁': ['cang2', 'jing1', 'ge2'],
    '隐藏': ['yin3', 'cang2'],
    '躲藏': ['duo3', 'cang2'],
    '收藏': ['shou1', 'cang2'],
    '潜藏': ['qian2', 'cang2'],
    // 处 (chu3 vs chu4)
    '处理': ['chu3', 'li3'],
    '相处': ['xiang1', 'chu3'],
    '处境': ['chu3', 'jing4'],
    '处分': ['chu3', 'fen4'],
    '处死': ['chu3', 'si3'],
    '处置': ['chu3', 'zhi4'],
    '处于': ['chu3', 'yu2'],
    '身处': ['shen1', 'chu3'],
    '共处': ['gong4', 'chu3'],
    '到处': ['dao4', 'chu4'],
    '何处': ['he2', 'chu4'],
    '深处': ['shen1', 'chu4'],
    '远处': ['yuan3', 'chu4'],
    '近处': ['jin4', 'chu4'],
    '好处': ['hao3', 'chu4'],
    '用处': ['yong4', 'chu4'],
    // 降 (xiang2 vs jiang4)
    '投降': ['tou2', 'xiang2'],
    '降服': ['xiang2', 'fu2'],
    '降妖': ['xiang2', 'yao1'],
    '降龙': ['xiang2', 'long2'],
    '下降': ['xia4', 'jiang4'],
    '降临': ['jiang4', 'lin2'],
    '降落': ['jiang4', 'luo4'],
    // 调 (diao4 vs tiao2)
    '调查': ['diao4', 'cha2'],
    '调动': ['diao4', 'dong4'],
    '调遣': ['diao4', 'qian3'],
    '调虎离山': ['diao4', 'hu3', 'li2', 'shan1'],
    '语调': ['yu3', 'diao4'],
    '曲调': ['qu3', 'diao4'],
    '音调': ['yin1', 'diao4'],
    '低调': ['di1', 'diao4'],
    '高调': ['gao1', 'diao4'],
    '单调': ['dan1', 'diao4'],
    '调整': ['tiao2', 'zheng3'],
    '调息': ['tiao2', 'xi1'],
    '调理': ['tiao2', 'li3'],
    '调侃': ['tiao2', 'kan3'],
    '调笑': ['tiao2', 'xiao4'],
    // 应 (ying4 vs ying1)
    '答应': ['da1', 'ying5'],
    '回应': ['hui2', 'ying4'],
    '反应': ['fan3', 'ying4'],
    '应付': ['ying4', 'fu5'],
    '应对': ['ying4', 'dui4'],
    '应战': ['ying4', 'zhan4'],
    '应声': ['ying4', 'sheng1'],
    '感应': ['gan3', 'ying4'],
    '照应': ['zhao4', 'ying4'],
    '应该': ['ying1', 'gai1'],
    '应当': ['ying1', 'dang1'],
    '应有': ['ying1', 'you3'],
    // 假 (jia4 vs jia3)
    '放假': ['fang4', 'jia4'],
    '休假': ['xiu1', 'jia4'],
    '请假': ['qing3', 'jia4'],
    '假期': ['jia4', 'qi1'],
    '假日': ['jia4', 'ri4'],
    '真假': ['zhen1', 'jia3'],
    '假如': ['jia3', 'ru2'],
    '假装': ['jia3', 'zhuang1'],
    '假若': ['jia3', 'ruo4'],
    // 切 (qie1 vs qie4)
    '切菜': ['qie1', 'cai4'],
    '切开': ['qie1', 'kai1'],
    '切断': ['qie1', 'duan4'],
    '切磋': ['qie1', 'cuo1'],
    '切入': ['qie1', 'ru4'],
    '一切': ['yi1', 'qie4'],
    '急切': ['ji2', 'qie4'],
    '关切': ['guan1', 'qie4'],
    '亲切': ['qin1', 'qie4'],
    '确切': ['que4', 'qie4'],
    '切记': ['qie4', 'ji4'],
    // 教 (jiao1 vs jiao4)
    '教书': ['jiao1', 'shu1'],
    '教导': ['jiao4', 'dao3'],
    '教育': ['jiao4', 'yu4'],
    '教训': ['jiao4', 'xun4'],
    '教主': ['jiao4', 'zhu3'],
    '魔教': ['mo2', 'jiao4'],
    '掌教': ['zhang3', 'jiao4'],
    '请教': ['qing3', 'jiao4'],
    // 转 (zhuan4 vs zhuan3)
    '旋转': ['xuan2', 'zhuan4'],
    '转动': ['zhuan4', 'dong4'],
    '打转': ['da3', 'zhuan4'],
    '转圈': ['zhuan4', 'quan1'],
    '转身': ['zhuan3', 'shen1'],
    '转头': ['zhuan3', 'tou2'],
    '转眼': ['zhuan3', 'yan3'],
    '转瞬': ['zhuan3', 'shun4'],
    '转变': ['zhuan3', 'bian4'],
    // 弹 (dan4 vs tan2)
    '子弹': ['zi3', 'dan4'],
    '炮弹': ['pao4', 'dan4'],
    '炸弹': ['zha4', 'dan4'],
    '导弹': ['dao3', 'dan4'],
    '弹药': ['dan4', 'yao4'],
    '弹琴': ['tan2', 'qin2'],
    '弹指': ['tan2', 'zhi3'],
    '弹性': ['tan2', 'xing4'],
    '反弹': ['fan3', 'tan2'],
    // 背 (bei1 vs bei4)
    '背负': ['bei1', 'fu4'],
    '背着': ['bei1', 'zhe5'],
    '背包': ['bei1', 'bao1'],
    '背后': ['bei4', 'hou4'],
    '背影': ['bei4', 'ying3'],
    '背叛': ['bei4', 'pan4'],
    '背诵': ['bei4', 'song4'],
    '背书': ['bei4', 'shu1'],
    // 看 (kan1 vs kan4)
    '看守': ['kan1', 'shou3'],
    '看护': ['kan1', 'hu4'],
    '看门': ['kan1', 'men2'],
    '看管': ['kan1', 'guan3'],
    '看家': ['kan1', 'jia1'],
    '看见': ['kan4', 'jian4'],
    '看到': ['kan4', 'dao4'],
    '看来': ['kan4', 'lai2'],
    // 数 (shu3 vs shu4)
    '数落': ['shu3', 'luo5'],
    '数一数': ['shu3', 'yi1', 'shu3'],
    '数不清': ['shu3', 'bu4', 'qing1'],
    '屈指可数': ['qu1', 'zhi3', 'ke3', 'shu3'],
    '数字': ['shu4', 'zi4'],
    '数量': ['shu4', 'liang4'],
    '无数': ['wu2', 'shu4'],
    '数日': ['shu4', 'ri4'],
    '数年': ['shu4', 'nian2'],
    '数人': ['shu4', 'ren2'],
    '数道': ['shu4', 'dao4'],
    // 血 (xue4 vs xie3)
    '鲜血': ['xian1', 'xue4'],
    '血液': ['xue4', 'ye4'],
    '血脉': ['xue4', 'mai4'],
    '血海': ['xue4', 'hai3'],
    '血战': ['xue4', 'zhan4'],
    '心血': ['xin1', 'xue4'],
    '吐血': ['tu3', 'xue4'],
    // 薄 (bo2 vs bao2)
    '薄弱': ['bo2', 'ruo4'],
    '淡薄': ['dan4', 'bo2'],
    '微薄': ['wei1', 'bo2'],
    '单薄': ['dan1', 'bo2'],
    '刻薄': ['ke4', 'bo2'],
    '薄情': ['bo2', 'qing2'],
    '薄片': ['bao2', 'pian4'],
    '薄雾': ['bao2', 'wu4'],
    '薄纱': ['bao2', 'sha1'],
    '薄衣': ['bao2', 'yi1'],
  };

  /// Applies fallback polyphone phrase rules and full Mandarin tone sandhi to a
  /// contiguous clause of [MandarinSyllable]s (no internal sentence punctuation).
  static List<MandarinSyllable> applyClauseSandhi(
    List<MandarinSyllable> input,
  ) {
    if (input.isEmpty) {
      return const [];
    }
    final syllables = List<MandarinSyllable>.of(input);
    final clauseText = syllables.map((s) => s.char).join();

    // 1. Apply fallback polyphone overrides only for non-neural positions.
    _applyFallbackPolyphones(syllables, clauseText);

    // 2. Apply grammatical neutral tones & AA reduplication.
    _applyNeutralAndReduplication(syllables, clauseText);

    // 3. Apply 「一」 tone sandhi.
    _applyYiSandhi(syllables, clauseText);

    // 4. Apply 「不」 tone sandhi.
    _applyBuSandhi(syllables, clauseText);

    // 5. Apply 3rd-tone sandhi (3+3 -> 2+3) respecting word boundaries.
    _applyThirdToneSandhi(syllables);

    return syllables;
  }

  static void _applyFallbackPolyphones(
    List<MandarinSyllable> syllables,
    String clauseText,
  ) {
    final n = syllables.length;
    var i = 0;
    while (i < n) {
      var matched = false;
      final maxLen = (n - i).clamp(1, 4);
      for (var len = maxLen; len >= 2; len--) {
        final sub = clauseText.substring(i, i + len);
        final override = fallbackPolyphonePhrases[sub];
        if (override != null && override.length == len) {
          for (var k = 0; k < len; k++) {
            final cur = syllables[i + k];
            if (cur.isFromNeuralDisambiguator) {
              continue;
            }
            final parsed = splitPinyinAndTone(override[k]);
            if (parsed != null) {
              syllables[i + k] = cur.copyWith(
                pinyinBase: parsed.base,
                tone: parsed.tone,
              );
            }
          }
          i += len;
          matched = true;
          break;
        }
      }
      if (!matched) {
        i++;
      }
    }
  }

  static void _applyNeutralAndReduplication(
    List<MandarinSyllable> syllables,
    String clauseText,
  ) {
    final n = syllables.length;

    // (a) Always-neutral particles (except clause-initial exclamation like 啊！).
    for (var i = 0; i < n; i++) {
      final s = syllables[i];
      if (_alwaysNeutralParticles.contains(s.char) && i > 0) {
        syllables[i] = s.copyWith(tone: 5);
      }
    }

    // (b) Structural particles 的 / 地 / 得 / 了 / 着 / 过 when not inside a
    //     full-tone lexical word.
    for (var i = 0; i < n; i++) {
      final s = syllables[i];
      if (s.char != '的' &&
          s.char != '地' &&
          s.char != '得' &&
          s.char != '了' &&
          s.char != '着' &&
          s.char != '过') {
        continue;
      }
      if (_isInsidePreservedParticleWord(clauseText, i)) {
        continue;
      }
      if (s.char == '的' && i > 0) {
        syllables[i] = s.copyWith(pinyinBase: 'de', tone: 5);
      } else if (s.char == '地' && i > 0 && i + 1 < n) {
        // Adverbial marker (e.g. 慢慢地走, 安静地看着): precede-by-redup or
        // single-char segmented `地` before a non-punctuation char.
        final prevIsRedup =
            i >= 2 && syllables[i - 1].char == syllables[i - 2].char;
        if (prevIsRedup || s.wordLength == 1) {
          syllables[i] = s.copyWith(pinyinBase: 'de', tone: 5);
        }
      } else if (s.char == '得' && i > 0 && i + 1 < n && s.wordLength == 1) {
        if (!s.isFromNeuralDisambiguator) {
          syllables[i] = s.copyWith(pinyinBase: 'de', tone: 5);
        } else if (s.pinyinBase == 'de') {
          syllables[i] = s.copyWith(tone: 5);
        }
      } else if (s.char == '了' && i > 0 && s.wordLength == 1) {
        if (!s.isFromNeuralDisambiguator || s.pinyinBase == 'le') {
          syllables[i] = s.copyWith(pinyinBase: 'le', tone: 5);
        }
      } else if (s.char == '着' && i > 0 && s.wordLength == 1) {
        if (!s.isFromNeuralDisambiguator || s.pinyinBase == 'zhe') {
          syllables[i] = s.copyWith(pinyinBase: 'zhe', tone: 5);
        }
      } else if (s.char == '过' && i > 0 && s.wordLength == 1) {
        // Aspect marker `过` after verb (e.g. 去过, 见过, 说过) when not
        // followed by a noun/object that forms a full verb like `过河`.
        if (i == n - 1 ||
            syllables[i + 1].char == '了' ||
            syllables[i + 1].char == '的' ||
            syllables[i + 1].char == '吗') {
          syllables[i] = s.copyWith(tone: 5);
        }
      }
    }

    // (c) AA reduplication (看看, 听听, 妈妈, 爸爸, etc.) -> second char tone 5.
    for (var i = 0; i + 1 < n; i++) {
      final a = syllables[i];
      final b = syllables[i + 1];
      if (a.char == b.char && _reduplicatedNeutralChars.contains(a.char)) {
        // Avoid triggering inside AAA or AABB adverbial patterns (e.g. 慢慢地).
        final prevSame = i > 0 && syllables[i - 1].char == a.char;
        final nextSame = i + 2 < n && syllables[i + 2].char == a.char;
        final nextIsDe = i + 2 < n && syllables[i + 2].char == '地';
        if (!prevSame && !nextSame && !nextIsDe) {
          syllables[i + 1] = b.copyWith(tone: 5);
        }
      }
    }
  }

  static bool _isInsidePreservedParticleWord(String clauseText, int index) {
    final n = clauseText.length;
    for (var len = 2; len <= 4; len++) {
      if (len > n) {
        break;
      }
      final startMin = (index - len + 1).clamp(0, n - len);
      final startMax = index.clamp(0, n - len);
      for (var start = startMin; start <= startMax; start++) {
        if (start + len <= n) {
          final sub = clauseText.substring(start, start + len);
          if (_preserveFullToneParticleWords.contains(sub)) {
            return true;
          }
        }
      }
    }
    return false;
  }

  static void _applyYiSandhi(
    List<MandarinSyllable> syllables,
    String clauseText,
  ) {
    final n = syllables.length;
    for (var i = 0; i < n; i++) {
      final cur = syllables[i];
      if (cur.char != '一') {
        continue;
      }

      // 1. X一X verb reduplication (看一看, 试一试, 想一想) -> yi5.
      if (i > 0 && i + 1 < n && syllables[i - 1].char == syllables[i + 1].char) {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 5);
        continue;
      }

      // 2. Clause-final `一` -> citation 1st tone (yi1).
      if (i == n - 1) {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 1);
        continue;
      }

      // 3. Lexicalized 2-char words where `一` keeps 1st tone.
      if (i > 0 && _yiKeepTone1Words.contains(clauseText.substring(i - 1, i + 1))) {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 1);
        continue;
      }
      if (i + 1 < n &&
          _yiKeepTone1Words.contains(clauseText.substring(i, i + 2))) {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 1);
        continue;
      }

      // 4. Ordinal / numeric / counting contexts -> yi1.
      final prevChar = i > 0 ? syllables[i - 1].char : null;
      final next = syllables[i + 1];
      if (prevChar != null &&
          (_yiKeepTone1Prev.contains(prevChar) ||
              _chineseDigits.contains(prevChar))) {
        // Distinguish `不一会儿` / `不一样` / `不一定` / `一般`? Note: `不一` in
        // `不一定` / `不一样` / `不止一次` has `一` followed by 4th/other tone,
        // NOT word-final `不一`. Only keep yi1 after `不` if `一` is at word end
        // or clause end.
        if (prevChar == '不' && i + 1 < n && !_chineseDigits.contains(next.char)) {
          // Fall through to standard tone sandhi (`不一定` -> bu4 yi2 ding4).
        } else {
          syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 1);
          continue;
        }
      }
      if (_chineseDigits.contains(next.char) ||
          _yiKeepTone1Next.contains(next.char)) {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 1);
        continue;
      }

      // 5. Standard 「一」 sandhi based on following syllable's tone:
      //    - `个` has underlying 4th tone (`ge4`) even when neutralized (`ge5`).
      final effectiveNextTone = next.char == '个' ? 4 : next.tone;
      if (effectiveNextTone == 4) {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 2);
      } else if (effectiveNextTone == 1 ||
          effectiveNextTone == 2 ||
          effectiveNextTone == 3) {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 4);
      } else {
        syllables[i] = cur.copyWith(pinyinBase: 'yi', tone: 4);
      }
    }
  }

  static void _applyBuSandhi(
    List<MandarinSyllable> syllables,
    String clauseText,
  ) {
    final n = syllables.length;
    for (var i = 0; i < n; i++) {
      final cur = syllables[i];
      if (cur.char != '不') {
        continue;
      }

      // 1. A不A question pattern (好不好, 是不是, 行不行, 看不看) -> bu5.
      if (i > 0 && i + 1 < n && syllables[i - 1].char == syllables[i + 1].char) {
        syllables[i] = cur.copyWith(pinyinBase: 'bu', tone: 5);
        continue;
      }

      // 2. V不C potential complement (看不见, 听不清, 买不起) -> bu5.
      if (i > 0 &&
          i + 1 < n &&
          _buNeutralPatterns.contains(clauseText.substring(i - 1, i + 2))) {
        syllables[i] = cur.copyWith(pinyinBase: 'bu', tone: 5);
        continue;
      }

      // 3. Clause-final `不` -> citation 4th tone (bu4).
      if (i == n - 1) {
        syllables[i] = cur.copyWith(pinyinBase: 'bu', tone: 4);
        continue;
      }

      // 4. Before 4th tone -> bu2; otherwise -> bu4.
      final nextTone = syllables[i + 1].tone;
      if (nextTone == 4) {
        syllables[i] = cur.copyWith(pinyinBase: 'bu', tone: 2);
      } else {
        syllables[i] = cur.copyWith(pinyinBase: 'bu', tone: 4);
      }
    }
  }

  static void _applyThirdToneSandhi(List<MandarinSyllable> syllables) {
    final n = syllables.length;
    var i = 0;
    while (i < n) {
      if (syllables[i].tone != 3) {
        i++;
        continue;
      }
      var end = i + 1;
      while (end < n && syllables[end].tone == 3) {
        end++;
      }
      final runLen = end - i;
      if (runLen == 2) {
        syllables[i] = syllables[i].copyWith(tone: 2);
      } else if (runLen == 3) {
        final s0 = syllables[i];
        final s1 = syllables[i + 1];
        final s2 = syllables[i + 2];
        // Check prosodic structure:
        // - 1 + 2 (e.g. 纸|老虎, 小|雨伞, 很|勇敢) -> 3 + 2 + 3
        // - 2 + 1 (e.g. 展览|馆, 手写|板) or 1 + 1 + 1 (我|很|好) -> 2 + 2 + 3
        final isOnePlusTwo =
            s0.wordIndex != s1.wordIndex && s1.wordIndex == s2.wordIndex;
        if (isOnePlusTwo) {
          syllables[i + 1] = s1.copyWith(tone: 2);
        } else {
          syllables[i] = s0.copyWith(tone: 2);
          syllables[i + 1] = s1.copyWith(tone: 2);
        }
      } else if (runLen >= 4) {
        // First resolve intra-word 3rd-tone sequences (all but last in each word -> 2).
        for (var k = i; k < end - 1; k++) {
          if (syllables[k].wordIndex == syllables[k + 1].wordIndex) {
            syllables[k] = syllables[k].copyWith(tone: 2);
          }
        }
        // Then resolve any remaining adjacent 3+3 pairs left-to-right.
        for (var k = i; k < end - 1; k++) {
          if (syllables[k].tone == 3 && syllables[k + 1].tone == 3) {
            syllables[k] = syllables[k].copyWith(tone: 2);
          }
        }
      }
      i = end;
    }
  }

  /// Splits a tone-numbered pinyin string (e.g. `yi4`, `lv3`, `xie1`) into its
  /// lowercase base and tone integer (`1..5`). Returns `null` if invalid.
  static ({String base, int tone})? splitPinyinAndTone(String raw) {
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return null;
    }
    final lastCode = trimmed.codeUnitAt(trimmed.length - 1);
    if (lastCode >= 0x31 && lastCode <= 0x35) {
      final base = trimmed.substring(0, trimmed.length - 1);
      if (base.isEmpty) {
        return null;
      }
      return (base: base.replaceAll('ü', 'v').replaceAll('u:', 'v'), tone: lastCode - 0x30);
    }
    return (base: trimmed.replaceAll('ü', 'v').replaceAll('u:', 'v'), tone: 5);
  }
}
