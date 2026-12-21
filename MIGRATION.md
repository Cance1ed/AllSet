# 安装或升级 All Set

1. 完全退出游戏，在 `Interface/AddOns` 下并排安装 `AllSet`、`AllSet_Enchants`、`AllSet_Supplies`、`AllSet_Gear`、`AllSet_Wardrobe`、`AllSet_Professions`、`AllSet_Classes`、`AllSet_Scenarios`、`AllSet_Threat` 和 `AllSet_InstanceGuard`。请勿将子插件嵌套在 `AllSet` 内。
2. 重新启动游戏，在插件列表展开 All Set。保留核心，按需勾选其他模块。首次安装新目录需要重启游戏，仅重载界面可能无法识别新目录。
3. 输入 `/prep settings` 查看当前角色设置。专业助手和职业助手在首次升级时各自继承旧工坊开关。存档仍由核心管理，无需删除 WTF 或复制已有的 AllSet 存档。

自动换装、幻化间和防爆本的独立开关在「设置 → 实验性功能」。防爆本默认关闭。输入 `/prep guard` 可配置计数规则。首次启用从本机当前状态开始估算，不导入其他插件的记录。

仇恨预警默认关闭，已手动选择的开关保持不变。原有字号、不透明度和动效强度会沿用到四个阶段。输入 `/prep threat` 可预览和启用，实际预警只在小队副本和团队副本内生效，不限人数。

## Installing or upgrading All Set

Install all ten folders side by side under `Interface/AddOns` and restart the game completely. Keep the core enabled. Select add-ons in the game list and configure each character with `/prep settings`. Both assistants inherit the old Workshop switch on first upgrade. Scenarios starts disabled and defaults to manual mode. Use `/prep threat` to preview and position the threat warning.

Scenarios, Wardrobe and Instance Guard have independent switches under Experimental Features. Instance Guard is off by default. Use `/prep guard` to change its local estimates. It starts tracking when enabled and does not import other add-ons' records.

Threat alerts are off by default. Explicit character preferences are preserved. All four stages inherit the existing font size, opacity and effect strength. Previewing an alert does not enable it. Combat alerts only run in dungeons and raids, regardless of group size.

# Legacy migration from AuctionGearPicker

Version 2.0.2 uses `Interface/AddOns/AllSet/AllSet.toc`, with saved variables named `AllSetGlobalDB` and `AllSetDB`.

For new installations, follow the steps above.

To keep settings and auction scan caches from an installation using the old `AuctionGearPicker` folder:

1. Exit World of Warcraft completely and keep a backup of your `WTF` folder.
2. In the account-level and each character's `SavedVariables` directory, copy `AuctionGearPicker.lua` to `AllSet.lua`. Only do this if `AllSet.lua` does not already contain settings you want to keep.
3. In each copied file, rename the top-level `AuctionGearPickerGlobalDB` assignment to `AllSetGlobalDB`, or `AuctionGearPickerDB` to `AllSetDB`. Keep the table contents unchanged. Matching `.lua.bak` files can be copied and renamed in the same way.
4. Install the complete All Set package. Move the old `AuctionGearPicker` addon folder outside `Interface/AddOns` so only one version loads.
5. Restart the game and enable **All Set** in the addon list.

## 中文

2.0.2 起使用 `AllSet/AllSet.toc`，存档变量为 `AllSetGlobalDB` 和 `AllSetDB`。

旧版升级如需保留配置与扫描缓存，请先完全退出游戏并备份 WTF。在账号及各角色的 `SavedVariables` 目录中，将 `AuctionGearPicker.lua` 复制为 `AllSet.lua`，仅将顶层变量名 `AuctionGearPickerGlobalDB` / `AuctionGearPickerDB` 改成 `AllSetGlobalDB` / `AllSetDB`，其余数据保持原样。对应 `.lua.bak` 可以同样处理。若已有需要保留的 `AllSet.lua`，请勿覆盖。将旧插件目录移出 AddOns，安装完整的 All Set 插件包，然后重启游戏。
