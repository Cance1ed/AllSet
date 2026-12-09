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
