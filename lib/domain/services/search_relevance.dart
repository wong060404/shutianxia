/// Pure-Dart search query normalization, Traditional↔Simplified Chinese script
/// folding, junk-result filtering, and multi-signal relevance scoring shared
/// across built-in book sources, public-domain catalogs, and web discovery.
class SearchRelevance {
  const SearchRelevance._();

  static final RegExp _bookBracketPattern = RegExp(
    r'[《》〈〉「」『』【】\[\]（）()""'
    "'"
    r'<>]',
  );
  static final RegExp _nonWordPattern = RegExp(
    r'[\s\-_—–·•,，.。:：;；!！?？/\\|+]+',
  );

  /// Common SEO / book-site noise suffixes appended to web page titles.
  static final RegExp _siteTitleSuffixPattern = RegExp(
    r'(\s*[-–—|｜_]\s*.*$)|'
    r'(最新章[節节].*$)|'
    r'(無彈窗.*$)|(无弹窗.*$)|'
    r'(TXT[全全本]*下[載载].*$)|(txt[全全本]*下[載载].*$)|'
    r'(全本[小書书][說说].*$)',
    caseSensitive: false,
  );

  /// Additional reading-intent suffixes stripped only when computing exact
  /// title match scores (so `駱駝祥子全文閱讀` scores like `駱駝祥子`).
  static final RegExp _readingSuffixPattern = RegExp(
    r'(免[費费]?[全全文]*[閱阅][讀读].*$)|'
    r'(全文[免免費费]*[閱阅][讀读].*$)|'
    r'(在[線线][閱阅][讀读].*$)|'
    r'(全文$)',
    caseSensitive: false,
  );

  /// Obvious navigation / site-chrome labels sometimes captured by loose
  /// Legado book-source CSS rules.
  static const Set<String> _navChromeTitles = {
    '首页',
    '主页',
    '排行榜',
    '排行',
    '分类',
    '书架',
    '我的书架',
    '全本',
    '完本',
    '全本小说',
    '登录',
    '注册',
    '更多',
    '下一页',
    '上一页',
    '目录',
    '返回',
    '联系我们',
    '关于我们',
  };

  /// Non-book derivative / review / encyclopedia keywords penalized when not
  /// explicitly requested by the user's query.
  static const List<String> _noiseKeywords = [
    '同人',
    '读后感',
    '书评',
    '影评',
    '剧评',
    '百科',
    '百度百科',
    '维基百科',
    '解析',
    '解说',
    '剧情介绍',
    '分集剧情',
    '演员表',
    '漫画',
    '有声',
    '广播剧',
    '听书',
    '攻略',
    '问答',
    '讨论',
  ];

  /// High-frequency Traditional → Simplified Chinese character folding map
  /// covering classic literature, modern Chinese web novels, and author names.
  static const Map<String, String> _tradToSimp = {
    '丟': '丢',
    '並': '并',
    '乾': '干',
    '亂': '乱',
    '亞': '亚',
    '佈': '布',
    '來': '来',
    '侶': '侣',
    '俠': '侠',
    '倉': '仓',
    '個': '个',
    '們': '们',
    '倫': '伦',
    '側': '侧',
    '偵': '侦',
    '偽': '伪',
    '傑': '杰',
    '備': '备',
    '傢': '家',
    '傭': '佣',
    '傳': '传',
    '債': '债',
    '傷': '伤',
    '傾': '倾',
    '僅': '仅',
    '僑': '侨',
    '價': '价',
    '儀': '仪',
    '億': '亿',
    '優': '优',
    '兒': '儿',
    '內': '内',
    '兩': '两',
    '冊': '册',
    '凍': '冻',
    '凱': '凯',
    '別': '别',
    '刪': '删',
    '則': '则',
    '剛': '刚',
    '剝': '剥',
    '創': '创',
    '劃': '划',
    '劇': '剧',
    '劉': '刘',
    '劍': '剑',
    '劑': '剂',
    '勁': '劲',
    '動': '动',
    '務': '务',
    '勝': '胜',
    '勞': '劳',
    '勢': '势',
    '勳': '勋',
    '勵': '励',
    '勸': '劝',
    '匯': '汇',
    '區': '区',
    '協': '协',
    '卻': '却',
    '厭': '厌',
    '厲': '厉',
    '參': '参',
    '叢': '丛',
    '吳': '吴',
    '吶': '呐',
    '呂': '吕',
    '員': '员',
    '問': '问',
    '啞': '哑',
    '啟': '启',
    '喚': '唤',
    '喪': '丧',
    '喬': '乔',
    '單': '单',
    '嗎': '吗',
    '嘆': '叹',
    '嘯': '啸',
    '噴': '喷',
    '嚇': '吓',
    '嚴': '严',
    '囑': '嘱',
    '國': '国',
    '圍': '围',
    '園': '园',
    '圓': '圆',
    '圖': '图',
    '團': '团',
    '執': '执',
    '堅': '坚',
    '堯': '尧',
    '報': '报',
    '場': '场',
    '塊': '块',
    '塵': '尘',
    '墜': '坠',
    '墮': '堕',
    '墳': '坟',
    '墾': '垦',
    '壇': '坛',
    '壓': '压',
    '壘': '垒',
    '壞': '坏',
    '壩': '坝',
    '壯': '壮',
    '壺': '壶',
    '壽': '寿',
    '夠': '够',
    '夢': '梦',
    '夥': '伙',
    '夾': '夹',
    '奧': '奥',
    '奪': '夺',
    '奮': '奋',
    '妝': '妆',
    '娛': '娱',
    '婁': '娄',
    '婦': '妇',
    '媽': '妈',
    '嬌': '娇',
    '嬰': '婴',
    '孫': '孙',
    '學': '学',
    '宮': '宫',
    '寢': '寝',
    '實': '实',
    '寧': '宁',
    '審': '审',
    '寫': '写',
    '寬': '宽',
    '寵': '宠',
    '寶': '宝',
    '將': '将',
    '專': '专',
    '尋': '寻',
    '對': '对',
    '導': '导',
    '屆': '届',
    '屢': '屡',
    '層': '层',
    '屬': '属',
    '岡': '冈',
    '嶺': '岭',
    '嶼': '屿',
    '嶽': '岳',
    '巒': '峦',
    '巔': '巅',
    '帥': '帅',
    '師': '师',
    '帳': '帐',
    '帶': '带',
    '幀': '帧',
    '幣': '币',
    '幫': '帮',
    '幹': '干',
    '幾': '几',
    '庫': '库',
    '廁': '厕',
    '廂': '厢',
    '廈': '厦',
    '廚': '厨',
    '廟': '庙',
    '廠': '厂',
    '廢': '废',
    '廣': '广',
    '廬': '庐',
    '廳': '厅',
    '張': '张',
    '強': '强',
    '彈': '弹',
    '彥': '彦',
    '後': '后',
    '徑': '径',
    '從': '从',
    '復': '复',
    '徵': '征',
    '徹': '彻',
    '悅': '悦',
    '悶': '闷',
    '惡': '恶',
    '惱': '恼',
    '愛': '爱',
    '態': '态',
    '慘': '惨',
    '慶': '庆',
    '憂': '忧',
    '憊': '惫',
    '憑': '凭',
    '憫': '悯',
    '憲': '宪',
    '憶': '忆',
    '懇': '恳',
    '應': '应',
    '懲': '惩',
    '懷': '怀',
    '懸': '悬',
    '懺': '忏',
    '懼': '惧',
    '戀': '恋',
    '戰': '战',
    '戲': '戏',
    '戶': '户',
    '拋': '抛',
    '捲': '卷',
    '掃': '扫',
    '掙': '挣',
    '掛': '挂',
    '採': '采',
    '揀': '拣',
    '揚': '扬',
    '換': '换',
    '揮': '挥',
    '損': '损',
    '搖': '摇',
    '搗': '捣',
    '搶': '抢',
    '摯': '挚',
    '撈': '捞',
    '撐': '撑',
    '撥': '拨',
    '撫': '抚',
    '撲': '扑',
    '擁': '拥',
    '擇': '择',
    '擊': '击',
    '擋': '挡',
    '擔': '担',
    '據': '据',
    '擠': '挤',
    '擬': '拟',
    '擰': '拧',
    '擴': '扩',
    '擺': '摆',
    '擾': '扰',
    '攏': '拢',
    '攔': '拦',
    '攜': '携',
    '攝': '摄',
    '攣': '挛',
    '攤': '摊',
    '敘': '叙',
    '敵': '敌',
    '數': '数',
    '斂': '敛',
    '斬': '斩',
    '斷': '断',
    '於': '于',
    '時': '时',
    '晉': '晋',
    '晝': '昼',
    '暈': '晕',
    '暉': '晖',
    '暢': '畅',
    '暫': '暂',
    '曆': '历',
    '曉': '晓',
    '曠': '旷',
    '書': '书',
    '會': '会',
    '朧': '胧',
    '東': '东',
    '條': '条',
    '棄': '弃',
    '棟': '栋',
    '棧': '栈',
    '棲': '栖',
    '楊': '杨',
    '楓': '枫',
    '業': '业',
    '極': '极',
    '榮': '荣',
    '構': '构',
    '槍': '枪',
    '樂': '乐',
    '標': '标',
    '樞': '枢',
    '樣': '样',
    '樹': '树',
    '橋': '桥',
    '機': '机',
    '檔': '档',
    '檢': '检',
    '檯': '台',
    '櫻': '樱',
    '欄': '栏',
    '權': '权',
    '歎': '叹',
    '歐': '欧',
    '歡': '欢',
    '歲': '岁',
    '歷': '历',
    '歸': '归',
    '殘': '残',
    '殞': '殒',
    '殤': '殇',
    '殲': '歼',
    '殺': '杀',
    '殼': '壳',
    '毀': '毁',
    '氣': '气',
    '決': '决',
    '沒': '没',
    '沖': '冲',
    '況': '况',
    '涼': '凉',
    '淒': '凄',
    '淨': '净',
    '減': '减',
    '湯': '汤',
    '準': '准',
    '溝': '沟',
    '滄': '沧',
    '滅': '灭',
    '滌': '涤',
    '滸': '浒',
    '滾': '滚',
    '滿': '满',
    '漁': '渔',
    '漢': '汉',
    '漲': '涨',
    '漸': '渐',
    '漿': '浆',
    '潑': '泼',
    '潔': '洁',
    '潛': '潜',
    '潤': '润',
    '澤': '泽',
    '濁': '浊',
    '濃': '浓',
    '濕': '湿',
    '濟': '济',
    '濤': '涛',
    '濫': '滥',
    '濱': '滨',
    '濺': '溅',
    '濾': '滤',
    '瀉': '泻',
    '瀏': '浏',
    '瀝': '沥',
    '瀟': '潇',
    '瀧': '泷',
    '瀨': '濑',
    '瀰': '弥',
    '瀾': '澜',
    '灣': '湾',
    '災': '灾',
    '為': '为',
    '烏': '乌',
    '無': '无',
    '煉': '炼',
    '煙': '烟',
    '煩': '烦',
    '熱': '热',
    '熾': '炽',
    '燈': '灯',
    '燒': '烧',
    '營': '营',
    '燦': '灿',
    '爍': '烁',
    '爐': '炉',
    '爛': '烂',
    '爭': '争',
    '爺': '爷',
    '爾': '尔',
    '牆': '墙',
    '牽': '牵',
    '犧': '牺',
    '狀': '状',
    '狹': '狭',
    '猶': '犹',
    '獄': '狱',
    '獅': '狮',
    '獎': '奖',
    '獨': '独',
    '獵': '猎',
    '獸': '兽',
    '獻': '献',
    '現': '现',
    '瑤': '瑶',
    '瑪': '玛',
    '環': '环',
    '瓊': '琼',
    '產': '产',
    '畝': '亩',
    '畢': '毕',
    '畫': '画',
    '異': '异',
    '當': '当',
    '疊': '叠',
    '瘋': '疯',
    '瘡': '疮',
    '療': '疗',
    '發': '发',
    '皚': '皑',
    '皺': '皱',
    '盜': '盗',
    '盞': '盏',
    '盡': '尽',
    '監': '监',
    '盤': '盘',
    '盧': '卢',
    '盪': '荡',
    '眾': '众',
    '睜': '睁',
    '瞞': '瞒',
    '瞭': '了',
    '矚': '瞩',
    '矯': '矫',
    '碩': '硕',
    '確': '确',
    '碼': '码',
    '磚': '砖',
    '礙': '碍',
    '礦': '矿',
    '祿': '禄',
    '禍': '祸',
    '禦': '御',
    '禪': '禅',
    '禮': '礼',
    '禱': '祷',
    '禿': '秃',
    '稅': '税',
    '種': '种',
    '稱': '称',
    '穀': '谷',
    '積': '积',
    '穩': '稳',
    '穫': '获',
    '窮': '穷',
    '窺': '窥',
    '竄': '窜',
    '竅': '窍',
    '競': '竞',
    '筆': '笔',
    '節': '节',
    '範': '范',
    '築': '筑',
    '簡': '简',
    '簽': '签',
    '籃': '篮',
    '籌': '筹',
    '粵': '粤',
    '糧': '粮',
    '紀': '纪',
    '約': '约',
    '紅': '红',
    '紋': '纹',
    '納': '纳',
    '紐': '纽',
    '純': '纯',
    '紗': '纱',
    '紙': '纸',
    '級': '级',
    '紛': '纷',
    '紡': '纺',
    '細': '细',
    '終': '终',
    '組': '组',
    '結': '结',
    '絕': '绝',
    '絞': '绞',
    '絡': '络',
    '給': '给',
    '統': '统',
    '絲': '丝',
    '經': '经',
    '綜': '综',
    '綠': '绿',
    '維': '维',
    '綱': '纲',
    '網': '网',
    '綴': '缀',
    '綸': '纶',
    '綻': '绽',
    '縣': '县',
    '縱': '纵',
    '總': '总',
    '繪': '绘',
    '繼': '继',
    '續': '续',
    '罰': '罚',
    '罵': '骂',
    '罷': '罢',
    '羅': '罗',
    '羈': '羁',
    '義': '义',
    '習': '习',
    '聖': '圣',
    '聞': '闻',
    '聯': '联',
    '聰': '聪',
    '聲': '声',
    '職': '职',
    '聽': '听',
    '肅': '肃',
    '脈': '脉',
    '脫': '脱',
    '腦': '脑',
    '腳': '脚',
    '臉': '脸',
    '臟': '脏',
    '臥': '卧',
    '臨': '临',
    '臺': '台',
    '與': '与',
    '興': '兴',
    '舉': '举',
    '舊': '旧',
    '艦': '舰',
    '艱': '艰',
    '莊': '庄',
    '華': '华',
    '萬': '万',
    '葉': '叶',
    '蒼': '苍',
    '蓋': '盖',
    '蓮': '莲',
    '蔣': '蒋',
    '蔥': '葱',
    '蕭': '萧',
    '薑': '姜',
    '薩': '萨',
    '藍': '蓝',
    '藝': '艺',
    '藥': '药',
    '蘆': '芦',
    '蘇': '苏',
    '蘊': '蕴',
    '蘋': '苹',
    '蘭': '兰',
    '處': '处',
    '虛': '虚',
    '虜': '虏',
    '號': '号',
    '虧': '亏',
    '螢': '萤',
    '蟲': '虫',
    '蠻': '蛮',
    '術': '术',
    '衛': '卫',
    '衝': '冲',
    '裏': '里',
    '補': '补',
    '裝': '装',
    '裡': '里',
    '製': '制',
    '複': '复',
    '褲': '裤',
    '襲': '袭',
    '見': '见',
    '規': '规',
    '覓': '觅',
    '視': '视',
    '親': '亲',
    '覺': '觉',
    '覽': '览',
    '觀': '观',
    '觸': '触',
    '訂': '订',
    '計': '计',
    '訊': '讯',
    '討': '讨',
    '訓': '训',
    '託': '托',
    '記': '记',
    '訪': '访',
    '設': '设',
    '許': '许',
    '訴': '诉',
    '診': '诊',
    '註': '注',
    '証': '证',
    '評': '评',
    '詛': '诅',
    '詞': '词',
    '詢': '询',
    '試': '试',
    '詩': '诗',
    '詭': '诡',
    '話': '话',
    '該': '该',
    '詳': '详',
    '誅': '诛',
    '誇': '夸',
    '誌': '志',
    '認': '认',
    '誕': '诞',
    '誘': '诱',
    '語': '语',
    '誠': '诚',
    '誤': '误',
    '說': '说',
    '誰': '谁',
    '課': '课',
    '調': '调',
    '談': '谈',
    '請': '请',
    '論': '论',
    '諸': '诸',
    '諺': '谚',
    '諾': '诺',
    '謀': '谋',
    '謂': '谓',
    '謎': '谜',
    '謝': '谢',
    '謠': '谣',
    '謹': '谨',
    '證': '证',
    '識': '识',
    '譜': '谱',
    '譯': '译',
    '議': '议',
    '護': '护',
    '譽': '誉',
    '讀': '读',
    '變': '变',
    '讓': '让',
    '讚': '赞',
    '豈': '岂',
    '豐': '丰',
    '豔': '艳',
    '豬': '猪',
    '貓': '猫',
    '貝': '贝',
    '貞': '贞',
    '負': '负',
    '財': '财',
    '貢': '贡',
    '貧': '贫',
    '貨': '货',
    '貪': '贪',
    '貫': '贯',
    '責': '责',
    '貴': '贵',
    '買': '买',
    '貸': '贷',
    '費': '费',
    '貼': '贴',
    '貿': '贸',
    '賀': '贺',
    '資': '资',
    '賈': '贾',
    '賊': '贼',
    '賓': '宾',
    '賜': '赐',
    '賞': '赏',
    '賠': '赔',
    '賢': '贤',
    '賣': '卖',
    '賦': '赋',
    '質': '质',
    '賭': '赌',
    '賴': '赖',
    '賺': '赚',
    '賽': '赛',
    '贈': '赠',
    '贊': '赞',
    '贏': '赢',
    '趕': '赶',
    '趙': '赵',
    '趨': '趋',
    '蹤': '踪',
    '躍': '跃',
    '軀': '躯',
    '車': '车',
    '軌': '轨',
    '軍': '军',
    '軒': '轩',
    '軟': '软',
    '軸': '轴',
    '較': '较',
    '載': '载',
    '輔': '辅',
    '輕': '轻',
    '輛': '辆',
    '輝': '辉',
    '輩': '辈',
    '輪': '轮',
    '輯': '辑',
    '輸': '输',
    '轉': '转',
    '轟': '轰',
    '辦': '办',
    '辭': '辞',
    '辯': '辩',
    '農': '农',
    '迴': '回',
    '這': '这',
    '連': '连',
    '進': '进',
    '遊': '游',
    '運': '运',
    '過': '过',
    '達': '达',
    '違': '违',
    '遙': '遥',
    '遠': '远',
    '遲': '迟',
    '遷': '迁',
    '選': '选',
    '遺': '遗',
    '邁': '迈',
    '還': '还',
    '邊': '边',
    '邏': '逻',
    '郵': '邮',
    '鄉': '乡',
    '鄧': '邓',
    '鄭': '郑',
    '鄰': '邻',
    '醜': '丑',
    '醫': '医',
    '釋': '释',
    '釘': '钉',
    '針': '针',
    '釣': '钓',
    '鈴': '铃',
    '銀': '银',
    '銅': '铜',
    '銘': '铭',
    '銷': '销',
    '鋒': '锋',
    '鋪': '铺',
    '鋼': '钢',
    '錄': '录',
    '錢': '钱',
    '錦': '锦',
    '錫': '锡',
    '錯': '错',
    '鍵': '键',
    '鍾': '钟',
    '鎮': '镇',
    '鏡': '镜',
    '鐘': '钟',
    '鐵': '铁',
    '鑄': '铸',
    '鑑': '鉴',
    '鑒': '鉴',
    '鑽': '钻',
    '鑿': '凿',
    '長': '长',
    '門': '门',
    '閃': '闪',
    '閉': '闭',
    '開': '开',
    '閒': '闲',
    '間': '间',
    '閣': '阁',
    '閨': '闺',
    '閩': '闽',
    '閱': '阅',
    '閻': '阎',
    '闆': '板',
    '闊': '阔',
    '闖': '闯',
    '關': '关',
    '陣': '阵',
    '陰': '阴',
    '陳': '陈',
    '陸': '陆',
    '陽': '阳',
    '隊': '队',
    '階': '阶',
    '際': '际',
    '隨': '随',
    '險': '险',
    '隱': '隐',
    '隸': '隶',
    '隻': '只',
    '雙': '双',
    '雜': '杂',
    '雞': '鸡',
    '離': '离',
    '難': '难',
    '雲': '云',
    '電': '电',
    '霧': '雾',
    '靈': '灵',
    '靜': '静',
    '韓': '韩',
    '韻': '韵',
    '響': '响',
    '頁': '页',
    '頂': '顶',
    '頃': '顷',
    '項': '项',
    '順': '顺',
    '須': '须',
    '預': '预',
    '頑': '顽',
    '頒': '颁',
    '頓': '顿',
    '領': '领',
    '頭': '头',
    '頻': '频',
    '顆': '颗',
    '題': '题',
    '額': '额',
    '顏': '颜',
    '願': '愿',
    '顛': '颠',
    '類': '类',
    '顧': '顾',
    '顯': '显',
    '風': '风',
    '颱': '台',
    '飄': '飘',
    '飛': '飞',
    '飢': '饥',
    '飯': '饭',
    '飲': '饮',
    '飽': '饱',
    '飾': '饰',
    '養': '养',
    '餘': '余',
    '館': '馆',
    '馬': '马',
    '馭': '驭',
    '馮': '冯',
    '馳': '驰',
    '駐': '驻',
    '駕': '驾',
    '駝': '驼',
    '駭': '骇',
    '駱': '骆',
    '騎': '骑',
    '騙': '骗',
    '騰': '腾',
    '騷': '骚',
    '驅': '驱',
    '驕': '骄',
    '驗': '验',
    '驚': '惊',
    '驛': '驿',
    '體': '体',
    '髮': '发',
    '鬆': '松',
    '鬥': '斗',
    '鬧': '闹',
    '鬱': '郁',
    '魚': '鱼',
    '魯': '鲁',
    '鮮': '鲜',
    '鯉': '鲤',
    '鯨': '鲸',
    '鳥': '鸟',
    '鳳': '凤',
    '鳴': '鸣',
    '鴉': '鸦',
    '鴨': '鸭',
    '鴻': '鸿',
    '鵝': '鹅',
    '鶴': '鹤',
    '鷹': '鹰',
    '鹽': '盐',
    '麗': '丽',
    '麥': '麦',
    '麵': '面',
    '黃': '黄',
    '點': '点',
    '黨': '党',
    '齊': '齐',
    '齋': '斋',
    '齒': '齿',
    '齡': '龄',
    '龍': '龙',
    '龐': '庞',
    '龜': '龟',
  };

  /// Cleans user input by stripping book brackets (`《》`, `「」`, etc.) and
  /// normalizing spaces while preserving user's intended script.
  static String sanitizeQuery(String raw) {
    return raw
        .replaceAll(_bookBracketPattern, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Folds common Traditional Chinese characters into Simplified Chinese so
  /// queries match Simplified book sources and catalogs seamlessly.
  static String toSimplified(String input) {
    if (input.isEmpty) {
      return '';
    }
    final buffer = StringBuffer();
    var changed = false;
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      final mapped = _tradToSimp[ch];
      if (mapped != null && mapped != ch) {
        buffer.write(mapped);
        changed = true;
      } else {
        buffer.write(ch);
      }
    }
    return changed ? buffer.toString() : input;
  }

  /// Strips noisy website suffixes (`_最新章节`, `- 笔趣阁`, `全文阅读`) from web
  /// page titles for cleaner display and fairer relevance comparison.
  static String stripSiteTitleSuffix(String rawTitle) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final stripped = trimmed.replaceFirst(_siteTitleSuffixPattern, '').trim();
    if (stripped.length >= 2) {
      return stripped;
    }
    return trimmed;
  }

  /// Normalizes a book title, author, or query into canonical Simplified
  /// lowercase without punctuation or whitespace for exact/substring matching.
  static String normalizeForMatch(String raw) {
    if (raw.isEmpty) {
      return '';
    }
    final simplified = toSimplified(raw).toLowerCase();
    return simplified
        .replaceAll(_bookBracketPattern, '')
        .replaceAll(_nonWordPattern, '')
        .trim();
  }

  /// Splits a sanitized query into non-empty normalized tokens (e.g. `凡人修仙傳 忘語`
  /// -> `['凡人修仙传', '忘语']`).
  static List<String> normalizedTokens(String rawQuery) {
    final sanitized = sanitizeQuery(rawQuery);
    if (sanitized.isEmpty) {
      return const [];
    }
    return sanitized
        .split(RegExp(r'\s+'))
        .map(normalizeForMatch)
        .where((t) => t.isNotEmpty)
        .toList();
  }

  /// Returns whether a hit parsed from a Legado book source is genuinely
  /// relevant to [query], filtering out unrelated "hot recommendations" or
  /// site navigation links returned by broken/loose book sources.
  static bool isRelevantBookSourceHit({
    required String query,
    required String title,
    String author = '',
  }) {
    final normQuery = normalizeForMatch(query);
    final normTitle = normalizeForMatch(stripSiteTitleSuffix(title));
    final normAuthor = normalizeForMatch(author);
    if (normQuery.isEmpty || normTitle.isEmpty) {
      return false;
    }
    if (_navChromeTitles.contains(normTitle)) {
      return false;
    }

    // 1. Direct match on full normalized query against title or author.
    if (normTitle.contains(normQuery) || normAuthor.contains(normQuery)) {
      return true;
    }
    if (normTitle.length >= 2 && normQuery.contains(normTitle)) {
      return true;
    }

    // 2. Multi-token query (e.g. "三國演義 羅貫中" or "凡人修仙傳 忘語").
    final tokens = normalizedTokens(query);
    if (tokens.length >= 2) {
      final combined = '$normTitle $normAuthor';
      var matchedTokens = 0;
      for (final token in tokens) {
        if (token.isNotEmpty &&
            (combined.contains(token) ||
                _charOverlapRatio(token, normTitle) >= 0.7 ||
                (normAuthor.isNotEmpty &&
                    _charOverlapRatio(token, normAuthor) >= 0.7))) {
          matchedTokens++;
        }
      }
      if (matchedTokens >= 1 &&
          (matchedTokens / tokens.length >= 0.5 ||
              normTitle.contains(tokens.first))) {
        return true;
      }
    }

    // 3. Fuzzy character overlap for partial / variant book titles (e.g.
    //    "三国演义" vs "三国志演义"). Require high overlap so random books
    //    sharing 1 common character ("大", "仙", "之") are rejected.
    if (normQuery.length >= 2) {
      final titleOverlap = _charOverlapRatio(normQuery, normTitle);
      final authorOverlap = normAuthor.isEmpty
          ? 0.0
          : _charOverlapRatio(normQuery, normAuthor);
      if (titleOverlap >= 0.65 || authorOverlap >= 0.8) {
        return true;
      }
    }

    return false;
  }

  /// Computes a deterministic relevance score (`0..1200`) for ranking search
  /// results across book sources, public-domain catalogs, and web discovery.
  static int scoreResult({
    required String query,
    required String title,
    String author = '',
    String description = '',
    String sourceUrl = '',
    String catalogId = '',
    bool hasLastChapter = false,
  }) {
    final normQuery = normalizeForMatch(query);
    if (normQuery.isEmpty) {
      return 0;
    }

    final cleanedTitle = stripSiteTitleSuffix(title);
    final scoringTitle = cleanedTitle
        .replaceFirst(_readingSuffixPattern, '')
        .trim();
    final normTitle = normalizeForMatch(
      scoringTitle.length >= 2 ? scoringTitle : cleanedTitle,
    );
    final normRawTitle = normalizeForMatch(title);
    final normAuthor = normalizeForMatch(author);
    final normDesc = normalizeForMatch(description);
    final tokens = normalizedTokens(query);

    var score = 0;

    // 1. Primary title matching (strongest signal).
    if (normTitle == normQuery || normRawTitle == normQuery) {
      score += 620;
    } else if (normTitle.startsWith(normQuery)) {
      final extraChars = (normTitle.length - normQuery.length).clamp(0, 20);
      score += 440 - (extraChars * 8);
    } else if (normTitle.contains(normQuery)) {
      final extraChars = (normTitle.length - normQuery.length).clamp(0, 24);
      score += 340 - (extraChars * 6);
    } else if (normTitle.length >= 2 && normQuery.contains(normTitle)) {
      final diff = (normQuery.length - normTitle.length).clamp(0, 20);
      score += 360 - (diff * 8);
    }

    // 2. Multi-token query ("Title Author") boost when title & author both hit.
    if (tokens.length >= 2) {
      final firstToken = tokens.first;
      if (score == 0) {
        if (normTitle == firstToken) {
          score += 520;
        } else if (normTitle.startsWith(firstToken)) {
          score += 360;
        } else if (normTitle.contains(firstToken)) {
          score += 260;
        }
      }
      var authorMatched = false;
      for (final token in tokens.skip(1)) {
        if (normAuthor.isNotEmpty &&
            (normAuthor == token || normAuthor.contains(token))) {
          authorMatched = true;
          break;
        }
      }
      if (authorMatched) {
        score += 200;
      }
    }

    // 3. Direct author search match (e.g. searching "羅貫中" or "金庸").
    if (normAuthor.isNotEmpty) {
      if (normAuthor == normQuery) {
        score += 380;
      } else if (normAuthor.contains(normQuery)) {
        score += 230;
      }
    }

    // 4. Fuzzy character overlap fallback when exact/substring didn't fire.
    if (score == 0 && normQuery.length >= 2) {
      final titleOverlap = _charOverlapRatio(normQuery, normTitle);
      if (titleOverlap >= 0.5) {
        score += (titleOverlap * 200).round();
      } else if (normDesc.contains(normQuery)) {
        score += 75;
      }
    } else if (normDesc.contains(normQuery)) {
      score += 20;
    }

    // 5. Penalize derivative / encyclopedia / review noise unless user asked for it.
    for (final keyword in _noiseKeywords) {
      if (!normQuery.contains(keyword) &&
          (normRawTitle.contains(keyword) || normTitle.contains(keyword))) {
        score -= 180;
        break;
      }
    }

    // 6. Small quality & completeness tie-breaker (never overrides title accuracy).
    if (score > 0) {
      if (catalogId == 'book_source') {
        if (normAuthor.isNotEmpty) score += 16;
        if (hasLastChapter) score += 14;
        if (normDesc.isNotEmpty) score += 8;
      } else if (catalogId == 'wikisource') {
        score += 18;
      } else if (catalogId == 'internet_archive' || catalogId == 'gutenberg') {
        score += 12;
      } else if (catalogId == 'web_discovery') {
        final lowerUrl = sourceUrl.toLowerCase();
        if (lowerUrl.endsWith('.epub') ||
            lowerUrl.endsWith('.txt') ||
            lowerUrl.contains('/book') ||
            lowerUrl.contains('/novel') ||
            lowerUrl.contains('wikisource.org') ||
            lowerUrl.contains('ctext.org')) {
          score += 20;
        }
      }
    }

    return score < 0 ? 0 : score;
  }

  /// Threshold indicating a high-confidence title or author match (used by
  /// book-source search to avoid stopping early on weak/loose matches).
  static bool isStrongMatch(int score) => score >= 320;

  static double _charOverlapRatio(String needle, String haystack) {
    if (needle.isEmpty || haystack.isEmpty) {
      return 0.0;
    }
    final needleRunes = needle.runes.toSet();
    final haystackRunes = haystack.runes.toSet();
    var matched = 0;
    for (final r in needleRunes) {
      if (haystackRunes.contains(r)) {
        matched++;
      }
    }
    return matched / needleRunes.length;
  }
}
