# All Set 2.5.32

## 中文

- 修复防爆本在同队反复进出、跑尸或过图时队员列表暂时为空而重复计次的问题。
- 返回已识别的副本进度时，沿用该进度的记录，其他副本的恢复倒计时保持不变。名额已满时，单次实例编号变化不会额外计次，确认重置后仍会记录新的一趟。
- 合并能确认的历史重复记录。悬浮条显示已占用名额，进本记录保留实际计时条数，方便核对。

适用于魔兽世界无限服 1.60.1。防爆本为本地估算，实际限制以游戏提示为准。

## English

- Fixed duplicate dungeon entries during same-party re-entry, corpse runs and loading screens with temporarily empty rosters.
- Returning to a known instance reuses its record and preserves other recovery timers. At the configured limit, a single change in instance ID no longer counts as a new run. Confirmed resets still count.
- Consolidated confirmed duplicates in existing records. The floating bar shows occupied slots, while the history panel retains the number of active records for review.

For WoW Forever 1.60.1. Instance limits are estimated locally. In-game messages take precedence.

# All Set 2.5.31

## 中文

- 修复练级时漏提醒合剂的问题。按当前专精、等级和背包库存选择常用合剂，保留手选和关闭设置，不改动购物清单。
- 修复荆棘术进战后倒计时消失的问题。暂时读不到时间时沿用本人最后确认的到期时间，缺少记录时尝试由游戏显示倒计时。
- 元素抗性内置 769 件五系抗装，支持按部位和获取来源查询。首领参考扩充至 30 个副本及分区、72 组首领与抗性组合。
- 改进随机属性装备、永久附魔和全抗的识别，区分随身可换和待获取装备。命中下限只影响方案与风险提示，抗性套仍需手动切换。

适用于魔兽世界无限服 1.60.1。更新后建议重启游戏，以加载新增的抗装目录。

## English

- Fixed missing flask reminders while leveling. Suggestions use your current spec, level and bag contents. Manual choices, disabled reminders and shopping lists are preserved.
- Fixed the Thorns countdown disappearing in combat. If timing data becomes unavailable, All Set keeps your last confirmed expiry or asks the game to display the timer.
- Added 769 resistance items across five schools, searchable by slot and source. The boss selector now covers 72 boss and school combinations across 30 instances and wings.
- Improved detection of random suffixes, permanent enchants and all-resistance bonuses. The guide distinguishes gear you can equip from gear to obtain. Hit thresholds affect plans and warnings only. Resistance swaps remain manual.

For WoW Forever 1.60.1. Restart the game after updating to load the new resistance catalog.

# All Set 2.5.30

## 中文

- 修复增益提示初始化失败时反复创建界面框架的问题，减少长时间运行的开销。输入 `/prep buffdiag` 可查看本次登录的框架数和错误信息。
- 增益管理新增「团队检查」和「重要技能」。准备确认时可查看合剂、药剂、饱食和团队增益，支持筛选缺失、临期和未确认的成员。技能冷却支持本机施法观测、队友同步和独立悬浮条。
- 个人增益可按类别展开背包补给，调整顺序和提前提醒时间。改进武器强化、合剂冲突和圣骑士强效祝福判断，减少重复扫描。
- 「回城补给」放在打本补给内，只跟随团本和练级实际勾选的物品与数量。可优先取用银行和邮件库存，保留进城提醒。输入 `/prep town` 展开。
- 防爆本只统计小队本。旧团本记录不占次数，团本进度仍按角色同步。
- 修复拍卖配装悬停时物品提示卡在「正在获取物品信息」的问题。通用设置可分别关闭「猜你想买」和小地图图标。

适用于魔兽世界无限服 1.60.1。

## English

- Fixed repeated frame creation when buff indicators failed to initialize. Use `/prep buffdiag` to check frame counts and errors since the last UI reload.
- Added raid checks and cooldown tracking. Review flasks, elixirs, food and group buffs during ready checks. Filter missing, expiring or unconfirmed effects. Track key cooldowns from observed casts or teammate reports, with an optional floating bar.
- Group consumables by category and adjust their order and warning times. Improved weapon enhancements, flask conflict checks and Greater Blessings. Reduced repeated buff scans.
- Town restocking now uses only checked raid and leveling supplies and their quantities. Keep city reminders and optionally account for bank and mail stock. Open it in Supplies or with `/prep town`.
- Only dungeons count towards the instance limit. Older raid visits no longer count. Raid lockouts still sync separately for each character.
- Fixed auction gear tooltips getting stuck while loading item information. Auction suggestions and the minimap button can now be toggled separately in General Settings.

For WoW Forever 1.60.1.

# All Set 2.5.29

## 中文

- 战斗中只提醒缺失或临期的增益。进战前已显示的可用药剂可直接左键使用，无需按 Alt。补齐后图标隐藏，其他按钮不移位。战斗中新出现的提醒为只读。
- 红蓝药等即时补给默认不常驻，可在「增益管理 → 个人增益 → 战斗」手动勾选。睡袋临期时，即使战斗中暂时读不到状态，也会按已确认的到期时间继续倒数。
- 修复原队重置后再次进本可能漏计的问题，减少灭团跑尸时的误计。出本计时模式下，两趟分别恢复次数。
- 若旧版把两趟小队本合并，可用 `/prep guard split 副本名 HH:MM:SS HH:MM:SS` 按第一趟出本和第二趟重进的时间拆分最近一条匹配记录。仅修正本地估算，可撤销。

适用于魔兽世界无限服 1.60.1。

## English

- Combat reminders now show only missing or expiring buffs. Left-click potions already on the bar before combat without holding Alt. Replenished effects disappear without shifting other buttons. New reminders during combat are read-only.
- Pin instant items such as health and mana potions in Buff Manager → Personal Buffs → Combat. Sleeping Bag keeps its last confirmed expiry timer when aura data becomes unavailable.
- Fixed missed entries after a reset with the same group and improved corpse-run detection. In exit-based mode each run has its own recovery timer.
- To split a merged dungeon record, use `/prep guard split DungeonName HH:MM:SS HH:MM:SS` with the first exit and second entry times. This local correction can be undone.

For WoW Forever 1.60.1.

# All Set 2.5.28

## 中文

- 修复拍卖配装开启「仅看提升」后，主手有升级候选、全身总览却不显示武器的问题。已穿上或不再提升的旧选择会让位给新推荐，仍有提升的手选装备会保留。武器、戒指和饰品按组合判断。
- 修复清空搜索后，手动加入清单的未评分装备无法取消勾选的问题。
- 首次开启增益条或目标减益条会自动预览位置。左键拖动标题，图标实时跟随，松手保存。右键锁定单条，或点击「锁定并返回」一起确认。已有位置会保留，进战自动收起预览。

可在「增益管理」的「个人增益」或「目标减益」页面点击「预览并调整位置」。适用于魔兽世界无限服 1.60.1。

## English

- Fixed weapons appearing in the main-hand list but missing from the full outfit with the upgrades-only filter on. Equipped or outdated picks no longer block new recommendations. Manual upgrades are kept, and weapons, rings and trinkets are evaluated in pairs.
- Fixed an issue that prevented unchecking manually added, unscored gear after clearing a search.
- Buff and target debuff bars now preview their positions on first enable. Drag a header to move the icons with it and release to save. Right-click to lock one bar or confirm both together. Existing positions are preserved. The preview closes when combat starts.

Reposition either bar from its page in Buff Manager. For WoW Forever 1.60.1.

# All Set 2.5.27

## 中文

- 防爆本改为全账号统一统计。切换角色后，每小时已用次数、剩余次数、恢复倒计时和近 24 小时记录保持一致，无需再逐个角色开启「账号共享次数」。
- 计数规则、提示音和悬浮条设置全账号共享。升级后首次加载防爆本时沿用该角色的设置，保留已有进本记录。记录页与悬浮条提示会标明角色名。
- 团本首领进度、当前副本和重置状态仍按角色独立记录。撤销只影响当前角色的记录。

防爆本默认关闭，可输入 /prep guard 打开设置。次数为本机估算，以服务器提示为准。适用于魔兽世界无限服 1.60.1。

## English

- Instance Guard now counts entries across the account. Switching characters keeps the same hourly usage, available entries, recovery timers and 24-hour history. The per-character sharing toggle has been removed.
- Counting rules, alert sounds and floating bar settings are shared. The first character to load Instance Guard after the update supplies the initial settings. Existing visits are preserved. The history and bar tooltip show which character made each visit.
- Raid boss progress, active visits and resets remain separate for each character. Undo only affects the current character's records.

Instance Guard is off by default. Open its settings with /prep guard. Counts are local estimates. Server messages take precedence. For WoW Forever 1.60.1.

# All Set 2.5.26

## 中文

- 新增「增益管理 → 练级语音」，默认关闭，按角色保存。输入 /prep voice 可直接进入。可试听可爱、御姐、男侍、霸总四种中文音色，共 24 条提示。
- 屠龙者的咆哮、酋长的祝福和暴风城的力量可分别设置获得与临期播报，默认提前 5 分钟提醒。登录和重载不补报已有增益，多条提示依次播放。
- 暴风城的力量首次获得时正常播报。再次刷新前剩余不足 45 分钟才会再报，临期提醒始终按最新到期时间计算。
- 舒适的睡袋满 3 层后默认提前 15 分钟提醒，可单独调整。其他练级增益仍默认提前 2 分钟。修复重启后冷却时间异常、过图后漏提醒的问题，增加冷却倒计时选项。

适用于魔兽世界无限服 1.60.1。语音随包安装，无需额外语音插件。

## English

- Added optional leveling voice alerts under Buff Manager. Use /prep voice to preview four Mandarin voices and 24 clips. Automatic speech is off by default and saved per character.
- Configure gain and expiration alerts separately for Rallying Cry of the Dragonslayer, Warchief's Blessing and Might of Stormwind. The default warning is five minutes. Alerts play in sequence and existing buffs stay silent on login or UI reload.
- Might of Stormwind announces the first gain. Refreshes only play a gain alert when less than 45 minutes remained beforehand. Expiration warnings always follow the latest timer.
- At three stacks, Cozy Sleeping Bag now has a separate 15-minute warning. Other leveling buffs keep their two-minute default. Fixed cooldown timing after restart and missing reminders after zone changes. Added an optional cooldown countdown.

For WoW Forever 1.60.1. All voice clips are bundled. No additional voice addon is required.

# All Set 2.5.25

## 中文

- 增益管理补齐潜行者毒药、法师注入卷轴和术士武器石的低等级选项。根据实际武器、等级和背包库存选择，修复青蛙与老鼠魔宠生效后仍提示的问题。
- 练级时比较药剂和卷轴的属性强度，双属性药剂按当前专精分别判断收益。保留手动换选和购物清单。
- 脱战后，队友缺少你会施放的增益时，可点击图标为范围内的队友补齐。可在「提醒规则」中关闭。群体施法和优先给坦克补荆棘术默认关闭，群体法术可能消耗材料。
- 优化光环、守护、护盾与护甲识别。战斗怒吼、圣印等短效增益默认提前 20 秒提醒，可调整为 5 至 30 秒。
- 「个人增益 → 更多」新增圣印、圣光誓约、灵魂石、法力宝石、宠物、追踪、专业冷却和特殊道具等可选提醒，默认关闭。标为「仅提示」的项目需手动处理。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Added lower ranks of rogue poisons, mage weapon imbues and warlock weapon stones. Reminders check your weapon, level and inventory. Fixed reminders persisting with a frog or rat familiar active.
- Leveling reminders compare the strength of elixirs and scrolls and check both stats of dual-effect elixirs for your active spec. Manual choices and shopping lists are preserved.
- Out of combat, click to buff a nearby teammate who is missing a spell you know. You can disable this in the reminder rules. Group casts and tank priority for Thorns are off by default. Group spells may consume reagents.
- Improved detection of auras, aspects, shields and armor. Short buffs such as Battle Shout and seals default to a 20-second warning, adjustable from 5 to 30 seconds.
- Personal Buffs → More now offers optional reminders for seals, Oath of Light, Soulstones, mana gems, pets, tracking, profession cooldowns and special items. These start disabled. Information-only reminders require manual action.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.24

## 中文

- 修复练级时背包里有先知药剂（智力、精神各 +18）却没有提醒的问题。凶猛药剂、狡诈药剂和邪恶恢复药剂也会按当前专精和背包库存参与推荐。默认采购清单保持不变。
- 练级增益提醒支持力量、敏捷、智力、精神、耐力和保护卷轴的 I 至 IV 级，共 24 种。按角色等级和专精选择背包里能用的最高档，点击即可对自己使用。
- 药剂已覆盖的属性会跳过重复的卷轴提醒。增益生效后按原设置隐藏，练级时默认剩余两分钟再提醒。保留手动换选、单项关闭和团本套餐设置。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Fixed a missing leveling reminder for Elixir of the Sages (+18 Intellect and Spirit). Three other dual-effect elixirs are now considered based on your active spec and bag contents. Default shopping recommendations are unchanged.
- Leveling reminders now cover all 24 ranks of Strength, Agility, Intellect, Spirit, Stamina and Protection scrolls. The bar picks the highest usable rank in your bags for your level and spec. Click to use it on yourself.
- Matching elixirs suppress duplicate scroll reminders. Active buffs follow your display settings and reappear with two minutes left by default while leveling. Manual choices, individual opt-outs and raid packs are preserved.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.23

## 中文

- 修复部分料理进食时不显示进度的问题。练级和团本模式都能显示距获得餐食加成的倒计时和进度条，覆盖清单内 89 种料理、茶和冰沙。直接从背包换吃其他料理或吃掉最后一份也能计时，提前起身会取消进度。
- 校正 43 种料理的备用等级要求。仅恢复生命值的食物不再出现在饱食推荐中，原有购物清单和自定义套餐保留。
- 实战增益提醒跟随角色当前专精。预览其他专精的附魔或补给方案时，增益条继续使用当前专精的推荐和手动选择。
- 圣骑士悬停力量、智慧、王者祝福按钮时，可按职业查看全队实际覆盖人数和最短剩余时间，包含其他骑士施加的祝福。按钮上的待补人数仍按自己的分配计算。
- 修复开启「小时转分钟」后部分增益仍显示小时的问题。两小时显示为 120m，秒数和临期变色保持原样。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Fixed missing meal progress in leveling and raid modes. A bar and countdown show when the food buff will apply for all 89 meals, teas and smoothies on the lists. The timer follows what you actually consume, including the last serving, and stops when you stand up early.
- Corrected fallback level requirements for 43 foods. Health-only food is no longer recommended for Well Fed. Existing shopping lists and custom packs are preserved.
- Live buff reminders follow your active spec and its manual choices, even when you preview enchant or supply plans for another spec.
- Paladins can hover over Might, Wisdom or Kings to see coverage and the shortest remaining duration by class, including blessings from other paladins. Button counts still show your own outstanding assignments.
- Fixed cases where the hours-to-minutes option missed newly created buff icons. Two hours now shows as 120m. Seconds and expiration colors are unchanged.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.22

## 中文

- 拍卖行新增「猜你想买」。优先显示购物清单缺口，再按角色等级、职业和当前套餐推荐补给及缺失附魔所需的材料。点击可用 Auctionator 按缺口数量搜索，未启用搜索时可复制商品名。不会自动购买。
- 推荐面板跟随「备战」按钮的样式和缩放，按角色记住展开或收起状态。空间不足时会尝试换边或临时收起。
- 修复进战后增益提醒消失的问题。进战前显示的提醒会保留为只读图标，按住 Alt 可展开独立的快捷补给条。
- 进食、使用睡袋和在营火旁休息时，图标显示倒计时并暂停重复使用。睡袋显示当前层数及距下一层的预计秒数。
- 国服练级模式新增「资深冒险者的探险帐篷」提醒。休息经验不足本级的 20% 且可再次领取时显示。有玩具可点击搭建，没玩具也能查看小队帐篷提示。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Added shopping suggestions beside the Auction House. See shopping list shortages first, followed by supplies and missing enchant materials for your level, class and current pack. Click to search for the required quantity with Auctionator or copy the item name when search is unavailable. Purchases remain manual.
- The panel matches the Prep button's theme and scale. It remembers your choice to expand or collapse, and can move to the other side or temporarily collapse when space is tight.
- Fixed reminders disappearing on combat entry. Visible reminders stay on screen as read-only icons. Hold Alt to open a separate quick-use bar.
- Eating, sleeping bag and campfire icons now count down and prevent repeat clicks while in progress. The sleeping bag shows current stacks and estimated time to the next stack.
- On CN realms, leveling characters get an Adventurer's Tent reminder when rested XP is below 20% of a level and the benefit is available again. Owners can click to place the toy. Others see guidance on using a party member's tent.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.21

## 中文

- 主导航新增「增益管理」，可分别设置个人增益、目标减益和圣骑士祝福分配。「小时转分钟」移至个人增益，保留原有设置。
- 个人增益可自动切换练级和团本模式，结合职业、套餐和背包推荐补给。练级默认提前 2 分钟提醒，满层睡袋也遵循此设置。团本默认提前 5 分钟。
- 战斗中提示缺失的职业和团队增益，以及即将到期或在战斗中失效的消耗品。按住 Alt 可展开预先绑定的补给条。
- 目标减益默认在五人本和团本中追踪 10 组常用效果，另有 14 组可选。选中可攻击目标后显示缺失、层数和剩余时间。
- 提醒图标间距可调。缺失增益默认金边，缺失减益默认红边，可分别自选颜色、启用柔和呼吸或关闭高亮。
- 圣骑士可按职业或队员分配祝福，每次点击为下一位补祝福，条件合适时优先使用强效祝福。

适用于魔兽世界无限服 1.60.1。首次安装增益管理子插件后请完整重启游戏，输入 `/prep buffs` 打开设置。Auctionator 为可选依赖。

## English

- Added Buff Manager to the main navigation with Personal Buffs, Target Debuffs and Paladin-only Blessing Assignments. Hours to Minutes moved to Personal Buffs and retains its previous setting.
- Personal Buffs switches between leveling and raid profiles automatically. Suggestions reflect your class, supply pack and inventory. The default warning is 2 minutes for leveling, including a fully stacked sleeping bag, and 5 minutes for raids.
- Combat alerts cover missing class and group buffs, consumables nearing expiry and consumable effects lost during combat. Hold Alt to reveal the prebound action bar.
- Target Debuffs tracks 10 common effect groups by default in dungeons and raids, with 14 more available. Select a hostile target to see missing effects, stacks and time remaining.
- Adjust icon spacing and customize each bar separately. Missing buffs default to gold borders and missing debuffs to red. Choose a custom color, optional soft pulse or no highlight.
- Paladins can assign blessings by class or player. Each click buffs the next eligible player and favors Greater Blessings when appropriate.

For WoW Forever 1.60.1. Restart the game after installing the new module for the first time, then use `/prep buffs` to open it. Auctionator is optional.

# All Set 2.5.20

## 中文

- 龙息红椒、暗影之油和冰霜之油改为手选，仍可搜索和购买。已有自定义套餐及保存数量保持不变。
- 元素磨刀石不再受 P2 筛选限制。「按推荐」为适用的近战输出专精优先选择元素磨刀石，「按价格」为利刃和钝器匹配致密磨刀石或致密平衡石。
- 防骑优先使用巫师之油，惩戒骑根据当前装备的物理和法伤属性选择武器强化。
- 升级强化和团本备战共用武器油石互斥规则。每把武器只选一种强化，双持时主手用油仍可给副手选石。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Dragonbreath Chili, Shadow Oil and Frost Oil are now manual choices. They remain searchable and available for purchase. Existing custom packs and saved quantities are preserved.
- Elemental Sharpening Stones now appear without the P2 filter. Recommended mode favors them for eligible melee DPS specs. Price mode matches Dense Sharpening Stones or Dense Weightstones to the weapon.
- Protection Paladins favor Wizard Oil. Retribution Paladins choose between oil and stones based on the physical and spell damage stats of their equipped gear.
- Leveling and raid supplies now apply the same limit of one oil or stone per weapon. Dual wielders can pair a main-hand oil with an off-hand stone.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.19

## 中文

- 「打本补给 → 升级强化」新增 147 种药水、药剂和饮剂。红药和蓝药分栏，按角色等级推荐，战士和潜行者不显示蓝药。
- 按职业和专精推荐属性、输出、治疗和生存药剂。可叠加的效果分别列出，同类效果可在「换选」中替换，悬停查看受影响的推荐。
- 换选按专精保存，支持搜索、限价、调整数量和加入购物清单。团本备战模式跳过升级药品的行情查询。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Added 147 potions, elixirs and draughts to Leveling Supplies. Health and mana potions have separate categories with level-appropriate recommendations. Warriors and rogues skip mana potions.
- Buffs are tailored to class and specialization. Stackable effects appear separately. Hover over an alternative to see which recommendations it replaces.
- Choices are saved per spec and support search, price limits, quantities and the shopping list. Raid mode skips price lookups for leveling potions.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.18

## 中文

- 全量扫描及旧目录迁移不再清空自定义团本套餐、套餐修改和分组选项。
- 分帧读取快速扫描及补全物品链接，减少同一轮重复请求；多次扫描交错时保留较新的价格。
- 扫描中响应天赋变化，扫描结束或中断后补刷背包状态。换装时复用候选，仅重算需要调整护甲基准的部位。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Full scans and legacy catalog migration preserve custom raid packs, edits, and choices.
- Slice fast-scan processing and link recovery across frames, avoid duplicate requests per pass, and keep the newer prices when scans overlap.
- Handle talent changes during scans and refresh inventory after completion or cancellation. Reuse gear candidates and rescore slots whose armor reference changes.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.17

## 中文

- 防爆本总开关改为全账号生效，默认关闭。登录旧版已开启的角色可继承开启状态。计数规则、悬浮条设置和团本进度仍按角色保存。
- 小队本和团本共同计入每小时次数估算。计时期间返回可识别的同一团本进度会合并记录，击杀首领和刷新进度不额外计次。实际限制以游戏提示为准。
- 「团本进度」显示本机已同步的各角色进度和重置倒计时。开启后登录角色即可同步，也可手动刷新当前角色。修复无限服角色姓名显示不完整的问题。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Instance Guard now has one account-wide switch, off by default. Logging in on a previously enabled character carries over the old setting. Counting rules, bar settings and raid progress stay separate for each character.
- The hourly estimate now includes both dungeons and raids. Returning to the same identified raid lockout within the counting window reuses the visit. Boss kills and progress refreshes add no entries. In-game limits take precedence.
- The raid tab shows each synced character's progress and reset timer. Log in on each character to sync, or refresh the current character manually. Fixed incomplete character names on Forever.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.16

## 中文

- 「设置 → 实验性功能」集中管理自动换装、幻化间、防爆本和 Buff 小时转分钟。后两项默认关闭，已有方案和收藏保持不变。
- 新增防爆本悬浮条。默认按当前角色每小时 2 次估算，出本后分别倒计时 60 分钟。悬停查看详情，点击查看记录、调整规则或手动修正次数。团本进度单独显示，实际限制以游戏提示为准。
- 右上角增益可按剩余分钟显示。整两小时显示为 120m，剩一小时四十分钟显示为 100m。保留秒数和临期变色，支持原生和 EllesmereUI 默认增益栏。

首次升级请完整重启游戏，以便识别新的防爆本模块。适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Settings now groups automatic gear switching, Wardrobe, Instance Guard and Buff Minutes under Experimental Features. The two new options are off by default. Existing gear sets and favorites are preserved.
- Instance Guard estimates two dungeon entries per character per hour by default. Each entry recovers 60 minutes after you exit. Hover for details or click to see history, adjust rules and correct the count. Raid lockouts appear separately. In-game limits take precedence.
- Buff Minutes shows 120m for two hours and 100m for one hour and forty minutes. It keeps seconds and warning colors intact on the default Blizzard and EllesmereUI player buff bars.

Restart the game after upgrading so it can discover the new Instance Guard module. For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.15

## 中文

- 幻化间支持切换包括天裔在内的 9 个种族和男女模型。点「切回自己」会保留正在试穿的整套搭配。
- 新收藏的玩家穿搭默认按对方的种族和性别预览。旧收藏可手动选好模型，再点「更多 → 仅保存试穿模型」，保留原有装备与附魔。
- 收藏提示区分主副手实际装备和幻化外观。外观库会标注可识别的 NPC 武器，方便核对同款武器的收刀位置。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Try outfits on male and female models from nine races, including Skyborne. Switch back to your own character without changing the outfit.
- New player favorites open with the original player's race and sex. For older favorites, choose a model and save just the model from the More menu to keep the gear and enchants intact.
- Favorite tooltips distinguish equipped weapons from their appearances in both hands. The catalog flags known NPC weapons to help compare sheathing positions.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.14

## 中文

- 修复随身工坊交易侧栏偶尔被挤到屏幕另一端的问题。侧栏会贴近交易框，旁边已有其他交易面板时，优先排在它们右侧。
- 顶部悬浮条挡住侧栏时，优先上下错开。右侧面板过多时，会在交易框附近寻找空位，尽量不遮挡交易物品和确认按钮。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Fixed the Workshop trade panel sometimes jumping to the far side of the screen. It now stays close to the trade window and docks to the right of adjacent trade panels when space allows.
- The panel moves vertically to clear floating bars. If the row gets too long, it looks for a nearby spot that keeps trade slots and buttons accessible.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.13

## 中文

- 修复拍卖配装漏收新上架装备和纯特效装备的问题。快扫会补录可确认的固定属性装备，圣契、图腾和神像等无法计分的装备可手动选择。
- 原搜索框支持名称、物品 ID、部位和类型。搜索时也能看到已穿戴、未评分和没有提升的在售候选，清空搜索后恢复原筛选。「全选推荐」只勾选方案中的装备。
- 持双手武器且缺少合适的单手主手时，副手仍可搜索和单买。双持推荐会核对第二件的价格及装备唯一限制。
- 支持使用游戏原生全量扫描更新拍卖配装。升级后建议在拍卖行全量扫描一次，补齐旧缓存缺少的装备明细。

适用于魔兽世界无限服 1.60.1。快速扫描和采购搜索需要 Auctionator。

## English

- Fixed missing auction gear. Quick scans now add verified fixed-stat listings. Effect-only items such as librams, totems and idols remain available for manual selection even without a score.
- Search by name, item ID, slot or type. Results include listings for equipped items, unscored gear and alternatives without a score gain. Clearing the search restores your filters. Select All still checks only the recommended outfit.
- Off-hands remain searchable and can be bought separately when using a two-hander without a suitable main hand. Dual-wield recommendations check the second copy's price and unique-equip restrictions.
- The built-in full auction scan can now refresh gear independently. Run a full scan once after updating to fill gaps in older catalogs.

For WoW Forever 1.60.1. Quick scans and shopping searches require Auctionator.

# All Set 2.5.12

## 中文

- 交易助手会自动识别交易窗口旁的可见面板，优先贴在最右侧。右边放不下时，会尝试左侧或上下空位，尽量留出交易物品和确认按钮的位置。
- 其他面板打开、收起或移动时，助手会跟着调整。交易附魔、开锁、发水和发糖共用这套布局，无需配置插件名单。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- The trade helper detects visible panels beside the trade window and docks to their right. If space runs out, it looks for room on the left, above or below to keep trade slots and buttons accessible.
- The helper adjusts when nearby panels open, close or move. Enchanting, lockpicking, water and Healthstone trades all use the same layout without an addon list.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.11

## 中文

- 修复黑石塔等副本漏报仇恨的问题。小队副本和团队副本均可预警，不限人数。野外、战场和竞技场继续静默。
- 附魔师可在「附魔体检」中直接给身上的装备附魔。若装备已有相同效果，点击「附魔」可选择其他配方。
- 已学配方且材料和附魔棒齐全时，「附魔」按钮才会高亮。悬停可查看配方、工具和缺料数量。施法前会再次核对装备和材料。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Fixed missing threat alerts in Blackrock Spire and other dungeons. Alerts now work in dungeons and raids of any size and stay silent outdoors, in battlegrounds and in arenas.
- Enchanters can now enchant equipped items from the enchant audit. If the same effect is already applied, clicking Enchant opens the list of alternatives.
- Enchant highlights only when you know the recipe and have the required reagents and rod. Hover to see recipe details, tools and missing quantities. All Set rechecks the item and materials before casting.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.10

## 中文

- 修复上马后偶尔没换上「棍子上的胡萝卜」的问题。原先指定的那一枚无法匹配时，自动挡仅在背包中能确认唯一一枚已绑定、未锁定的胡萝卜时，才尝试穿到原指定的饰品栏。确认穿上后才更新方案。
- 上马时若装备暂时锁定，解锁后会重新检查骑乘状态和装备。胡萝卜的基础资料已齐全时，缺少战斗属性数据也能正常换装。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Fixed an issue that could leave Carrot on a Stick unequipped after mounting. If the original item can no longer be matched, automatic mode looks for a single soulbound, unlocked copy in your bags. It uses the trinket slot you selected and updates the preset only after confirming the swap.
- If an item is locked when you mount, All Set rechecks your mount and gear when it unlocks. Carrot on a Stick can now be equipped even when its combat stats are unavailable, provided its basic item data is loaded.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.9

## 中文

- 仇恨预警改为默认关闭，保留每个角色手动设置的开关。输入 `/prep threat` 可以先预览，再决定是否启用。
- 文字预警和提示音仅在 5 人副本和团队副本中生效。离开副本时立即清除提示，野外组团也不会触发。
- 新增经典细条、纯文字和宽进度条三种布局。预警、高仇恨、即将 OT 和已拉到四个阶段可分别调整颜色、字号、不透明度、动效及强度。支持单独重置当前阶段。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Threat warnings are now off by default. Each character keeps its explicit on or off setting. Use `/prep threat` to preview the alert before enabling it.
- Visual and sound alerts only run in five-player dungeons and raids. Leaving an instance clears active alerts. Outdoor groups do not trigger warnings.
- Choose a thin bar, text only, or a wide bar. Customize color, font size, opacity, animation and intensity separately for warning, high threat, about to pull and aggro gained. Reset any stage independently.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.8

## 中文

- 新增独立的「仇恨预警」模块。默认在仇恨比例超过 75% 且仇恨值超过 2,000 点时显示中央提示。确认拉到仇恨时立即提醒，低仇恨值不会挡住提醒。
- 默认监测当前目标和已被你拉到仇恨的其他可见敌人。也可选择「只看目标」或「群怪最高」。怪物临时点名时，单独显示「目标是你」。
- 可查看距离 OT 还差多少仇恨，以及差距缩小时的预计时间。输入 `/prep threat` 预览效果，调整位置、阈值和动效。默认对坦克隐藏，提示音默认关闭。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。首次安装新模块后请重启游戏。

## English

- Added the standalone Threat module. By default, a central warning appears above 75% of the pull threshold and 2,000 threat. Confirmed aggro always bypasses the minimum threat filter.
- Track your target plus other visible enemies you have aggro on, or switch to target only or highest threat. Being targeted without confirmed aggro has a separate indicator.
- See the remaining threat gap and estimated time to pull while closing it. Use `/prep threat` to preview and adjust position, thresholds and effects. Hidden for tanks by default, with sound off.

For WoW Forever 1.60.1. Auctionator is optional. Restart the game after installing the new module for the first time.

# All Set 2.5.7

## 中文

- 新增可选的「装备绿字简写」。在「设置 → 通用设置」开启后，已识别的简体中文常驻装备属性会显示成「治疗 +22 法伤 +7」「暴击 +1%」等。默认关闭。
- 保留原有绿字颜色、主动和触发特效，以及无法准确识别的原文。配装和扫描使用的物品数据不变。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Added an optional compact equipment stat display for Simplified Chinese tooltips. Enable it in General Settings to shorten recognized passive stats. Off by default.
- Preserves the original color, use and proc effects, and unrecognized text. Gear planning and scans still use the original item data.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.6

## 中文

- 新增「新版本提醒」。与公会和队伍中同样开启此功能的玩家交换版本号，发现更高版本时只在自己的聊天框提醒。战斗中会等到脱战再提示，同一版本 24 小时内不重复提醒。
- 输入 `/prep version` 查看当前版本和最近 30 天见过的更高版本。提醒默认开启，可在「设置 → 通用设置」关闭。此功能不查询下载平台，也不会自动更新。
- 修复过图、刚结束飞行或饰品暂时锁定时可能漏换骑速装备的问题。上马后会短暂复查骑乘状态和指定装备，原地不动也能换装。
- 骑速悬浮窗现在显示预计加成。静止时显示「移速未测」，移动后显示实测速度。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Added version notices. All Set exchanges version numbers with guild and group members who also have this feature enabled. Only you see the chat notice. Notices wait until combat ends and appear at most once per version every 24 hours.
- Use `/prep version` to see your version and the highest newer version seen in the past 30 days. Notices are on by default and can be disabled in General Settings. All Set does not contact download sites or install updates.
- Fixed missed riding gear swaps after loading screens, flight paths or temporary trinket locks. All Set briefly rechecks mount state and selected gear, even while you stand still.
- The riding display now shows the estimated bonus and distinguishes an unmeasured speed from a live reading while moving.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.5

## 中文

- 修复切换天赋时已启用的配装被误判为未绑定的问题。C 键方案编号变化时，按唯一名称找回并核对已有的装备记录。原编号下只改名、各部位装备仍一致时，跟随新名称。
- 登录或切换天赋时，如果角色装备管理暂时读不到方案，All Set 可用已保存的装备记录换装。确认方案已删除或无法核对装备时会暂停，保留重新导入和保存的入口。
- 减少副本战斗中的重复计算。同一帧多次切换目标或更新首领信息时，悬浮窗只更新一次场景和方案图标。脱战后重新核对当前天赋、目标和穿戴。
- 减少背包变动、拍卖扫描和列表翻页时的重复刷新。随身工坊只在对应操作界面显示时监听施法，脱战后仅在有变动时复查快捷键冲突。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Fixed enabled outfits appearing unbound when switching talents. If a character equipment set changes ID, All Set looks it up by its unique name and checks any saved gear records. It follows a rename at the same ID when the gear still matches in every slot.
- If the Equipment Manager list is temporarily unavailable at login or during a talent switch, All Set can use saved item records. Swapping pauses if a set was confirmed deleted or the gear cannot be verified. You can still import a set or save a new one.
- Reduced repeated work during dungeon combat. Target and boss changes in the same frame now trigger a single floating display update. All Set checks your current talent group, target and gear again when combat ends.
- Reduced repeated refreshes during bag changes, auction scans and paging. Workshop now listens for spell casts only while the relevant controls are visible and rechecks shortcut conflicts after combat only when something changed.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.4

## 中文

- 同一角色的所有天赋共用骑速指定和首选方案。切换天赋后，在主城或野外上马都能使用原来的指定，下马穿回本次上马前的装备。已有多套天赋骑速指定时，优先沿用正在使用的方案，其他方案保留为停用的备份。
- 修复骑马进入战斗后穿过副本入口，自动下马却仍戴着「棍子上的胡萝卜」的问题。进本后如果还在骑乘，会继续保留骑速装。下马并脱战后，自动穿回原来的装备。
- 过图时保留原装备记录。若脱战状态更新较慢或装备暂时锁定，插件会短暂复查，跳过玩家已手动更换的部位。
- 骑速换装新增「区域增配」，默认开启。自动挡会在已启用的骑速方案上，按所在地从背包挑选沙漠玫瑰、冬泉谷手套或瘟疫之地骑手两件套。优先用未指定的部位，只为提高总骑速换装。离开区域后恢复基础方案。
- 分开计算装备和附魔，比较可叠加的总收益、两件互斥的 5% 装备和圣骑士「正义追击」。骑乘时悬浮图标显示实测移速，悬停可查看两档坐骑的理论移速、缺少的加成和「飞奔的礼物」剩余时间。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Riding pins and the preferred riding outfit now apply to all talent groups on the same character. After switching talents, mounting in town or outdoors uses the same pins. Dismounting restores the gear worn before that ride. If several talent groups had their own pinned outfits, All Set favors the one in use and keeps the others as disabled backups.
- Fixed Carrot on a Stick staying equipped after entering combat on a mount and getting dismounted at an instance portal. Riding gear stays on while mounted. Your original gear returns once you are dismounted and out of combat.
- All Set now keeps track of the original items through loading screens and briefly rechecks combat status and item locks. It leaves manually changed slots alone.
- Regional upgrades are on by default. In automatic mode, an enabled riding outfit can use The Desert Rose, Winterspring gloves or two Rider of the Plaguelands pieces from your bags. All Set favors unpinned slots, swaps only for a net speed gain and restores the base outfit when you leave.
- Riding calculations now separate enchants from item bonuses and compare the stackable total with the two non-stacking 5% items and Pursuit of Justice. The floating icon shows measured movement speed while riding. Hover for both standard mount speed estimates, missing bonuses and the time left on Gift of Galloping.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.3

## 中文

- 每套 C 键装备方案只能绑定一栏天赋。导入时会标明已绑定的天赋，保存、另存为和同步都会阻止覆盖另一栏的方案。解除绑定后可重新分配。
- 旧版两栏共用同一套方案时，天赋 1 保留 C 键绑定，天赋 2 在 All Set 中保留独立副本。穿齐后可用新名称同步到 C 键。
- 亡灵特攻列表会标明「黎明之印」和「黎明符文」是任务「活跃的探子」的二选一奖励。已持有一件时，另一件显示「互斥」，不再提示获取或升级。任务已交但身上和背包都找不到奖励时，提示检查银行。
- 黎明饰品只占一个可用部位。专精目标装、手动指定和自动换装都会检查互斥关系，允许在同一栏替换，阻止同时穿戴两件。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Each Equipment Manager set can be linked to one talent group. Import shows which group owns a set. Save, Save As and Sync prevent overwriting the other group's set. Unlink it first to reassign it.
- If both groups previously shared a set, group 1 keeps the link and group 2 gets an independent copy in All Set. Equip the copy to sync it to Equipment Manager under a new name.
- The Undead gear list now marks Seal of the Dawn and Rune of the Dawn as alternative rewards from The Active Agent. Owning one removes the other from acquisition and upgrade suggestions. If the quest is complete and neither reward is equipped or in your bags, the guide suggests checking your bank.
- Dawn trinkets count toward one slot. Specialization recommendations, pinned outfits and automatic swaps respect the shared equip limit. You can replace one with the other in the same slot.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.2

## 中文

- 「野外骑速」更名为「骑速换装」，保留已有方案和指定部位。自动挡在铁炉堡等主城、休息区和允许骑乘的副本也能上马换装，下马还原。乘坐飞行路线时仍暂停自动换装。
- 骑乘进出主城时，如果骑速装备的生效条件没有变化，就保持穿戴，避免重复换装。沙漠玫瑰等有区域限制的装备仍按所在地判断。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Riding outfits now work wherever you can ride your own mount, including cities such as Ironforge, rest areas and mountable parts of instances. Existing outfits and pinned slots are preserved. Automatic mode restores your gear on dismount and stays paused on flight paths.
- Riding across a city boundary keeps your gear equipped when the same riding bonuses apply. Region-specific bonuses still depend on your location.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.1

## 中文

- 主副天赋现在可以互相编辑配装。点另一栏天赋名称，使用左侧箭头或每行「换选」预览装备，支持撤销。没有方案时默认填入当前穿戴，保存后在 All Set 启用，当前穿戴不变。切换天赋并穿齐后，可同步到 C 键装备管理。
- 野外骑速中指定装备部位后，会为当前天赋和专精保存并启用一套骑速方案。开启自动挡后，在公共野外上马只换指定部位，下马还原。例如将棍子上的胡萝卜指定到饰品 1，饰品 2 保持原样。
- 自动识别 2.5.0 已指定的骑速装备。再次指定会更新同一套方案，取消最后一件或清空指定会移除该方案。原有的独立方案保留，手动挡不会自动换装。
- 缩短上马、下马、切换天赋和脱战后的换装等待。背包和目标变化不会推迟换装，收到装备变化通知后会尽快核对实际穿戴。骑速换装时跳过背包中无关装备的属性读取。
- 野外骑速新增「主动防御」，默认关闭。自动挡骑乘时，选中的可攻击目标进入约 10 码就提前穿回原装。目标离开范围、死亡或取消选中满 2 秒后，若仍在野外骑乘则恢复骑速装。战斗中暂停换装。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Edit either talent group's gear without switching talents. Select the other group's name and use the slot arrows or row buttons to preview changes. New outfits start with your current gear. Save to enable the outfit in All Set without changing what you wear. Once you switch talents and equip the outfit, you can sync it to the character's Equipment Manager.
- Pinning riding gear now saves and enables an outfit for the current talent group and specialization. Automatic mode equips only pinned slots when mounting outdoors in the open world and restores them on dismount. Pinning Carrot on a Stick to Trinket 1 leaves Trinket 2 unchanged.
- Existing riding pins from 2.5.0 are recognized automatically. Changing pins updates the same outfit. Clearing the last pin removes that outfit and keeps separately saved outfits intact. Manual mode still requires a click.
- Mounting, dismounting, changing talent groups and leaving combat now take priority over bag and target updates. Gear changes trigger an early check of the equipped item. Riding swaps skip stat lookups for unrelated bag items.
- Added an opt-in Active Defense switch for automatic riding outfits. Your pre-mount gear is restored when a selected, attackable target comes within about 10 yards. Riding gear resumes after two seconds out of range or without a live target if you are still mounted outdoors. Gear changes pause in combat.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.5.0

## 中文

- 场景配装默认打开「天赋换装」。野外骑速、特攻配装、元素抗性各有独立开关，按角色保存，初始关闭。关闭时只保留左侧穿戴预览和开启入口。原方案会保留，重新开启后可继续使用。
- 插件列表新增 All Set 分组。核心保留设置、购物清单和共享数据，附魔体检、打本补给、拍卖配装、幻化间、专业助手和职业助手可独立启停。
- 随身工坊拆为两个助手。专业助手提供交易附魔、缺料清单和装备分解。职业助手提供盗贼开锁与制毒、法师理解卷轴和交易放箱。两个助手共用交易侧栏和背包快捷操作。
- 职业助手新增法师发水和术士发糖。制作按已学法术选档，发放按背包库存选档，两者都取对方能用的最高等级。每次点击放入一组水或一颗治疗石，交易仍由双方确认。可通过 `/prep water` 或 `/prep stone` 提前制作。
- 输入 `/prep settings` 可按角色选择模块。原随身工坊开关会迁移到两个助手，已有按键、配方、收藏、清单和缓存保留。
- 两个助手和整个幻化间按需加载。关闭配装或补给后会跳过相应的推荐计算。缺少模块时，其他页面仍可使用。
- 新增「场景配装」，可为双天赋绑定装备，按户外骑乘、地形、首领和怪物类型检索特攻。可选手动挡和自动挡。骑速套下马还原，战斗配装优先保住套装与命中，风险方案需手动确认。
- 天赋换装、野外骑速、特攻配装、元素抗性和我的方案分别展示，共用角色模型和装备栏。悬浮图标可拖动，支持自选方案图标、悬停切换和右键选择模式。按物品 ID 补充简体中文装备名。
- 在 C 键装备管理中删除方案后，失效的天赋绑定会暂停。再次点「保存」可沿用原名和图标，用当前穿戴重建。新方案通过核对后自动绑定并启用。
- 「元素抗性」支持火焰、冰霜、自然、暗影、奥术五系和 15 条首领场景，可比较装备抗性、查看缺件并保存。启用后可从悬浮菜单手动换装，自动挡不会套用抗性方案。
- 天赋换装完成后，自动挡在继续更换特攻装备前会先询问。可为当前角色记住选择，也可在天赋换装页恢复询问。
- 天赋方案可直接导入或保存到 C 键装备管理，保存或导入后自动启用，覆盖已有方案需确认。切天赋时即使处于手动挡也会换上绑定的装备。骑速、特攻和自定义方案仍需勾选启用。
- 保存或另存为时，输入已有名称可确认覆盖，保留该方案的图标和忽略部位。修复乘坐飞行路线时无法手动穿回已保存方案的问题。
- 特攻分类和装备行增加已获部位进度，补充中文首领和任务来源。悬停显示游戏原生物品提示，修复装备品质颜色和状态文字中外露的颜色代码。
- 天赋页点卡片名称配置对应天赋，点图标或「启用天赋」切换天赋。停用的旧方案可直接启用。当前天赋默认显示身上装备，左右两侧同步刷新，每行可直接「换选」并对照已保存的装备。
- 手动换装、自动换装和还原完成后，悬浮图标下方会显示方案和更换件数，随后淡出。
- 导入角色方案沿用原图标，自定义方案使用原生装备管理图库。左侧装备栏按品质显示边框，骑速和特攻页区分可替换、待获取与无提升部位。已穿的单件骑速加成也会计入比较。
- 增加专精目标装、任务奖励与掉落指引。可读取 Naowh、无限副本手册和 ForeverDB 已启用的资料。场景配装有独立设置卡和顶部标签，无需启用幻化间。首次输入 `/prep scene` 后可点「启用并打开」。
- 升级请将 8 个文件夹放到 `Interface/AddOns` 下并完全重启游戏。适用于魔兽世界无限服 1.60.1，Auctionator 为可选依赖。

## English

- Scenarios opens on the talent tab. Outdoor riding, situational gear and resistance gear now have independent per-character switches, all off by default. A closed page shows only worn gear and its switch. Saved sets stay available for later use.
- All Set now groups seven optional add-ons under one core. Enchants, Supplies, Gear, Wardrobe, Professions, Classes and Scenarios can be enabled independently. The core retains settings, the shopping list and shared data.
- Workshop now has two assistants. Professions handles trade enchanting, missing reagents and disenchanting. Classes handles rogue lockpicking and poisons, mage scrolls and lockbox placement. Both share the same trade panel and bag shortcuts.
- Mages and warlocks can make water or healthstones and offer them in trade. Each action selects the highest rank the recipient can use from your learned spells or bag inventory. Offer one stack of water or one stone per click. Both players confirm the trade. Use `/prep water` or `/prep stone` to prepare in advance.
- Choose modules for each character in `/prep settings`. Both assistants inherit the previous Workshop switch. Shortcuts, recipes, collections, lists and caches are preserved.
- The assistants and the full Wardrobe load on demand. Disabling Gear or Supplies skips the corresponding ranking work. Missing modules no longer leave empty tabs.
- Scenarios adds talent group presets, outdoor riding gear, conditional item search and optional automatic swaps. Dismounting restores riding gear. Combat builds check set bonuses and hit before swapping. Risky changes require manual confirmation.
- Talent, riding, situational, resistance and saved outfits have separate views with the shared character model and equipment slots. Hover the movable indicator to switch enabled outfits, choose custom icons and right-click its grip to change modes. Simplified Chinese gear labels use verified item IDs.
- Removing an Equipment Manager set pauses the affected talent binding. Save again to rebuild it from worn gear with its previous name and icon. The binding resumes once the client confirms the new set.
- The manual resistance view covers Fire, Frost, Nature, Shadow and Arcane with 15 encounter entries. Compare gear, find missing pieces and save a set. Enabling a resistance set adds it to the hover menu for manual use only.
- Automatic mode asks before replacing a newly equipped talent outfit with situational pieces. Remember this choice per character or turn the prompt back on in the talent view.
- Import or save a talent set in Equipment Manager to enable it immediately. Updates require confirmation. Switching talents equips the bound set even in manual mode. Riding, situational and custom outfits still require explicit activation.
- Enter an existing name to update that set after confirmation, keeping its icon and ignored slots. You can now manually equip a saved outfit during a flight path.
- Situational categories and gear rows show owned slots out of known slots. Hover for native item tooltips. Fixed quality colors, stray color codes and missing Simplified Chinese quest and boss labels.
- Select a talent card to edit its binding. Click the icon or the activation button to switch talents. You can also reactivate a disabled talent outfit. The active talent shows your current gear with a picker on each row and a comparison against saved items. Imported sets keep their Equipment Manager icons. Custom outfits use the native icon library.
- After a manual swap, automatic swap or gear restoration, a fading message beneath the floating icon shows the outfit and the number of pieces changed.
- Equipment slots now show quality borders. Riding and situational views highlight upgrade opportunities and dim unrelated slots. Riding comparisons account for known bonuses on currently equipped items.
- Use `/prep scene` to review specialization targets, quest rewards and acquisition paths. Scenarios has its own settings card and tab and works without Wardrobe. Optional integrations read installed Naowh, DungeonsForever and ForeverDB data.
- Install all eight folders side by side in `Interface/AddOns` and restart the game completely. For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.4.4

## 中文

- 修复交易附魔把高阶符文棒误判为缺少低阶棒的问题。例如，背包中有符文奥金棒，给项链附「法术强度」时无需再带符文真银棒。
- 交易第 7 格放入装备后，随身工坊会核对已学配方、背包材料和符文棒，点击附魔时再次检查。符文棒不会计入缺料清单。低阶棒仍不能替代高阶棒，其他工具和场地要求仍须满足。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Fixed a trade enchanting check that reported a missing lower-tier runed rod when a higher-tier one was in your bags. A Runed Arcanite Rod now satisfies the Runed Truesilver Rod requirement for Enchant Necklace - Spell Power.
- Workshop checks learned recipes, bag reagents and runed rods when the other player places an item in trade slot 7, then checks again on click. Rods stay off the shopping list. Lower-tier rods cannot replace higher-tier ones, and other tool and location requirements still apply.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.4.3

## 中文

- 随身工坊新增「检查冲突」。发现同键操作时，聊天框和物品提示会标出相关插件。可在工坊设置中查看详情、改键并重新检查。
- 分解装备可跟随背包触发按键，也可单独使用 Alt、Ctrl 或 Shift。兼修附魔的法师仍用「理解」处理卷轴，只有符合条件的装备才显示「分解」。点击时会再次核对物品。
- 随身工坊的交易侧栏沿用 All Set 主窗口的皮肤。交易中切换皮肤，开锁、放箱和附魔面板会一起更新。
- 角色选择界面的插件列表中，All Set 和 All Set - Wardrobe Data 都使用主窗口的护甲图标。
- 法师卷轴解读已并入背包快捷操作，移除了单独开关。原来关闭解读的角色也可直接使用。默认按住 Alt，左键点击标有「理解」的卷轴。自选触发键和装备分解设置保持不变。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Workshop checks for overlapping shortcuts and trade panels. Review warnings in chat, in bag tooltips or under Check conflicts in Workshop settings.
- Disenchant can follow the bag shortcut or use a separate Alt, Ctrl or Shift modifier. Mage scrolls always use Comprehension. Only eligible gear shows Disenchant, and Workshop checks the target again on click.
- Workshop's trade panel follows the main All Set theme. Switching themes during a trade immediately updates lockpicking, lockbox placement and enchanting.
- All Set and All Set - Wardrobe Data now display the main window's armor icon in the AddOns list.
- Mage scrolls now work whenever bag shortcuts are enabled, even if the old scroll option was off. Hold Alt or your chosen modifier and left-click a scroll marked Read. Disenchanting remains a separate option.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.4.2

## 中文

- 法师首次启用随身工坊时默认开启卷轴解读。按住 Alt 或自选触发键，看到「理解」后左键点击卷轴即可施法。已有角色保留原开关，可在 `/prep workshop` 的「背包操作」中调整。
- 修正法师卷轴误触发开锁的问题。按角色检查已学法术与理解等级，点击时重新核对背包格。未学技能、等级不足或解读关闭时显示对应提示。
- 主窗口显示当前加载的插件代码版本，避免重载后仍显示旧版标签。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Mage scrolls are enabled by default when a mage first enables Workshop. Hold Alt or your chosen modifier and left-click a scroll marked Read to cast Comprehend Scroll. Existing characters keep their settings under `/prep workshop`.
- Mage scrolls no longer trigger Pick Lock. Workshop checks learned spells and Comprehension skill, verifies the bag slot on click and explains missing requirements or disabled scroll actions.
- The main window now shows the version of the loaded code to avoid stale labels after a UI reload.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.4.1

## 中文

- 随身工坊的交易附魔现在可以直接点击。材料和工具齐全时，左键点击配方行或「附魔」，即可给对方第 7 格的装备附魔。若专业配方仍在加载，请等加载完成再点一次。
- 点击时会重新核对装备、配方和背包材料。缺料仍可点「＋清单」加入购物清单，交易由双方手动确认。
- 「工坊设置」已并入 All Set 主窗口，沿用当前皮肤。设置按功能分组，可查看快捷键和配方同步状态。输入 `/prep workshop` 可直达。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- In Workshop, left-click a ready recipe or its Enchant button to enchant the other player's item in trade slot 7. If your profession is still loading, click again once the recipes are ready.
- Workshop rechecks the item, recipe and reagents on click. You can still add missing reagents to the shopping list. Both players confirm the trade manually.
- Workshop settings now open inside All Set and use the active skin. Grouped controls show your key bindings and recipe sync status. Use `/prep workshop` to open the page.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.4.0

## 中文

- 新增可选模块「随身工坊」。输入 `/prep settings` 按角色开启，默认关闭。开启后可点「模块设置」或输入 `/prep workshop` 调整选项。
- 附魔师打开自己的专业界面同步配方后，交易侧栏会根据对方第 7 格的装备、已学配方、背包材料和工具列出可用附魔。悬停查看用量，点「＋清单」把缺少的可购买材料加入购物清单。拾取绑定材料和符文棒只作提示。
- 支持背包快捷开锁、交易开锁和放箱。毒药制造可选 10、20、40 或自定义数量。免材料配方可在按钮上滚动滚轮或使用临时快捷键，每次操作制造一次，达到目标即停止。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Workshop is an optional module, off by default for each character. Enable it in `/prep settings`, then use the module settings button or `/prep workshop` to configure it.
- Open your own Enchanting profession to sync learned recipes. The trade panel checks the item in the other player's non-traded slot, your reagents and your tools. Hover to see quantities or add missing tradable reagents to the shopping list. Bind-on-pickup items and rods are shown separately.
- Added bag and trade lockpicking, lockbox placement and poison crafting with presets of 10, 20 and 40 or a custom target. For reagent-free poisons, each wheel action over the button or temporary hotkey press makes one craft. Crafting stops at the target.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.3.11

## 中文

- 输入 `/prep raid`，将鼠标移到「团本备战」上，即可查看奥妮克希亚的巢穴所需的龙火护符是否随身携带。银行和邮件里的护符不计入。提示还会说明自然合剂在哪些团本有额外效果，以及进本后世界增益会消失。
- 按国服 12 月 12 日在线修正，将 27 种属性药剂的说明更新为持续 1 小时，冬泉火酒和提纯火酒更新为 30 分钟。已保存的数量和自定义套餐保持不变。
- 次级体质秘药显示为 +150 生命。更新特效治疗石、鞭根块茎和两种魔法点心的回血说明。夜龙之息和糖水茶分别列出回血与回蓝数值，回蓝量不变。

适用于魔兽世界无限服 1.60.1。Auctionator 为可选依赖。

## English

- Open `/prep raid` and hover over 团本备战 to check whether you are carrying the Drakefire Amulet for Onyxia’s Lair. Banked and mailed items do not count. The tooltip also lists the raids where Natural Flasks grant their extra bonuses and reminds you that world buffs are removed on entry.
- Updated 27 stat elixirs to show a one-hour duration and both Winterfall and Distilled Firewater to show 30 minutes. Saved quantities and custom packs are unchanged.
- Lesser Arcanum of Constitution now shows +150 health. Updated healing values for Major Healthstone, Whipper Root Tuber and both Manna Biscuits. Night Dragon’s Breath and Tea with Sugar now list health and mana separately. Mana restoration is unchanged.

For WoW Forever 1.60.1. Auctionator is optional.

# All Set 2.3.10

## 中文

- Auctionator 改为可选。不装也能检查附魔、选择补给和使用本地购物清单。设置中可关闭拍卖行扫描与搜索，保留已有清单和缓存；扫描按钮仍可点击，并会提示未安装或功能已关闭。
- 四种自然合剂不再受「含P2+」限制，可在适用方案的「含选配」列表中找到。仍是可选物资，保存的数量和限定区域的额外效果说明不变。

适用版本：魔兽世界无限服 1.60.1。只有拍卖行扫描、搜索和清单导出需要 Auctionator。

## English

- Auctionator is now optional. Enchant Audit, supply selection, and the local shopping list work without it. You can turn off auction scanning and search in Settings without clearing your list or cached data. The scan button stays clickable and explains what is missing or disabled.
- The four Natural Flasks are no longer gated behind the P2+ filter. They remain optional in applicable presets, with saved quantities and zone-specific bonus hints unchanged.

For WoW Forever 1.60.1. Auctionator is needed only for auction scanning, search, and list export.

# All Set 2.3.9

## 中文

- 附魔体检和拍卖配装现在可以直接换装。将鼠标移到装备栏位，点旁边的小箭头，即可查看可换装备并穿到该栏位。主副手、戒指和饰品都可以分别选择。换装后，附魔状态和拍卖装备的提升幅度会自动重算。
- 换装弹层、小箭头、悬停高亮和翻页按钮跟随当前皮肤，支持现代玻璃、暴雪现代和暴雪经典。点击装备栏位仍可查看方案，右键仍可勾选购物清单。

适用版本为魔兽世界无限服 1.60.1，需要 Auctionator。

## English

- Swap gear directly from Enchant Audit and Auction Gear. Hover over an equipment slot and click its arrow to see what you can equip there. You can target either hand, ring slot, or trinket slot individually. Enchant status and auction upgrade estimates update after the swap.
- The equipment flyout, slot arrows, hover highlights, and paging controls now follow the active skin in Modern Glass, Blizzard Modern, and Blizzard Classic. Left-clicking a slot still opens its plan, and right-clicking still toggles its shopping list selection.

For WoW Forever 1.60.1. Requires Auctionator.

# All Set 2.3.8

## 中文

- 附魔体检按 Wowhead 无限服指南更新了 28 个专精的方案，区分单手、双手和副手。神圣骑士双手首选强效治疗能量（+100 治疗、+34 法伤），单手首选启示。指南未列出适用附魔时，总览会显示「换选」中的第一项可用附魔，标为「部位备选」。
- 附魔总览新增「按推荐 / 按价格」。按价格只比较首选和合适的次选，报价不全时沿用首选。切换模式会保留手动勾选的购物清单。补给和附魔页的下拉菜单会完整显示选项名称。
- 当前装备的附魔已满足目标时，附魔总览和换选页会显示「已满足」，单买、购物清单和代工喊话都会扣除已完成的那一份。目标设为 2 时，只需再准备 1 份。
- 核对了无限服附魔的效果数值、配方材料和任务兑换费用，修正了部分治疗加成显示及秘药名称。

适用版本为魔兽世界无限服 1.60.1，需要 Auctionator。

## English

- Updated enchant plans for all 28 specializations using Wowhead’s WoW Forever guides, with separate choices for one-handers, two-handers and off-hands. Holy Paladins now get Mighty Healing Power (+100 healing, +34 spell damage) on two-handers and Revelation on one-handers. When a guide has no applicable entry, the overview shows the first available alternative from the slot picker.
- Added recommended and price-based enchant plans. Price mode compares the first choice with a suitable runner-up and keeps the first choice when quotes are incomplete. Switching modes preserves items already checked for purchase. Dropdowns on the enchant and consumable pages now show their full option names.
- An enchant already on the equipped item counts toward the target. The overview and slot picker show when the target is met. Single-item searches, the shopping list and enchanter requests all use the remaining quantity. A target of two requires just one more application when one is already in place.
- Reviewed Forever enchant effects, reagents and quest turn-in fees. Corrected several healing totals and arcanum names.

For WoW Forever 1.60.1. Requires Auctionator.

# All Set 2.3.7

## 中文

- 设置新增「拍卖配装」页签开关，默认开启。隐藏后导航自动重新排列，购物清单和拍卖扫描缓存不受影响。
- 自定义团本套餐可以独立保存补给勾选和目标数量。使用「同步已勾」或「另存当前为新套餐」保存，切换套餐时恢复已保存的勾选和数量。旧套餐与默认职业套餐保持兼容。

适用版本为魔兽世界无限服 1.60.1，需要 Auctionator。

## English

- Added a per-character setting to hide the Auction Gear tab. It is enabled by default. Hiding the tab reflows navigation without changing shopping-list items or cached auction scans.
- Custom raid packs now save selected consumables and their target quantities per pack. Sync the current selection or save it as a new pack; switching to a custom pack restores its saved selections and quantities. Existing packs and default spec presets remain compatible.

For WoW Forever 1.60.1. Requires Auctionator.

# All Set 2.3.6

## 中文

- 拍卖行右侧的「备战」按钮改为跟随拍卖行的界面层级，不再盖住后打开的专业技能窗口和其他插件窗口。
- 「备战」按钮不再每 0.5 秒重新定位，只在拍卖行打开、移动或改变大小时调整位置。
- 幻化间的外观数据（约 1.4 MB）拆分为按需加载的 **AllSet_Wardrobe** 子插件。未开启幻化间 Beta 时不再加载这部分数据，登录更快、内存占用更少。
  - 更新后请完全重启游戏一次，让游戏识别新的 AllSet_Wardrobe 文件夹，并确认它在插件列表中处于启用状态。
  - 如果缺少该子插件，开启幻化间时会在聊天框提示，不会报错。

适用版本为魔兽世界无限服 1.60.1，需要 Auctionator。

## English

- The "备战" (Prep) button beside the Auction House now follows the Auction House frame layer, so profession windows and other addon windows opened later are no longer covered by it.
- The Prep button no longer repositions itself every 0.5 seconds. It only moves when the Auction House opens, moves or resizes.
- The wardrobe appearance index (about 1.4 MB) now lives in a load-on-demand **AllSet_Wardrobe** sub-addon. It is no longer loaded unless the Wardrobe Beta is enabled, which speeds up login and saves memory.
  - After updating, fully restart the game once so it detects the new AllSet_Wardrobe folder, and make sure it is enabled in the addon list.
  - If the sub-addon is missing, enabling the wardrobe shows a chat message instead of an error.

For WoW Forever 1.60.1. Requires Auctionator.
