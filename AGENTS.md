# All Set 项目发版约定

## Git 提交署名

- 本仓库由助手代用户创建的提交，包括发版提交和 PR 分支提交，作者（Author）和提交者（Committer）都使用 `Cance1ed <49639598+Cance1ed@users.noreply.github.com>`。本机、临时克隆、工作树和云端任务都遵守此约定。不得使用 `Mark`、`Mark (AI assistant)`、`mark@users.noreply.github.com` 或其他占位身份。
- 提交前运行 `git var GIT_AUTHOR_IDENT` 和 `git var GIT_COMMITTER_IDENT` 核对实际生效的姓名和邮箱。如不一致，在当前仓库或当前命令中指定正确身份，检查环境变量是否覆盖配置。不要修改全局 Git 配置。
- 推送前用 `git log --format="%h %an <%ae> | %cn <%ce>" <基线>..HEAD` 核对本次新增的每个提交。发现助手代提交的署名不符，先修正再推送。推送后核对 GitHub 上的账号归属。保留其他真实贡献者的署名和 GitHub 自动生成的合并记录。

## 发布平台与版本

用户要求发布 All Set 时，默认同时发布到以下三个现有项目，除非用户当次明确指定其他范围。

- GitHub 仓库 `Cance1ed/AllSet`，发布版本标签和带安装包的正式 Release。
- CurseForge 项目 `All Set`，项目 ID `1855608`。
- 新手盒子项目 `All Set`，项目 ID `44338`。

三个平台使用相同的插件版本、游戏版本、插件内容和中英双语更新日志。发版后逐个平台核对版本记录。如果新手盒子已从 CurseForge 同步本版，核对文件并补齐双语版本日志，避免重复上传。向用户分别报告已公开、已提交待审核或失败的实际状态。
