# 开源准备清单（WhaleLink）

## 已完成
- 应用内加入「基于 RustDesk 定制」标识、版权信息与 AGPL-3.0 开源许可说明（设置 → 默认与关于 → 开源许可与版权信息）。
- 根目录包含 `LICENSE`（AGPL-3.0 全文）与 `NOTICE.md`（版权与第三方声明）。
- 源码中已移除私有 ID 服务器/中继服务器/Key 的默认值，默认改为 RustDesk 官方公共服务器 `rs-ny.rustdesk.com`，用户可在「设置 → 接口」自行配置。
- 设置页输入示例改为通用占位符（`id.example.com:21116` / `relay.example.com:21117`）。

## 发布前禁止提交/上传
- `HANDOVER.md`、`TASKBOOK.md`、`COMPARE_UU_TODESK.md`、`IMPROVEMENT_PLAN.md`、`compare_shots/` 等内部文档与截图。
- `dist/` 构建产物、`build/`、`.dart_tool/`、`target/`。
- 任何真实服务器地址、Key、账号、密码、设备代码、固定/临时密码、日志文件。
- 本地私有配置（请通过环境变量或本地未跟踪文件注入，不要写进源码）。

## 建议发布步骤
1. 仅将 `standalone/app`、`standalone/rustdesk`（按 AGPL 保留版权与许可）等需要开源的源码目录纳入仓库。
2. 清理 `.gitignore` 后再提交，确认 `git grep` 无私有接口/凭据。
3. 发布 Release 时附上源码获取方式与 AGPL-3.0 许可证。
