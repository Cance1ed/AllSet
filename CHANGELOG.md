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
