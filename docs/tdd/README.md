# 技术设计索引

按功能记录实现边界、状态、失败路径、回归测试和运行时验证。每份新设计写上状态、版本，并链到它覆盖的需求或架构决策。[生命周期](../README.md)

| 版本 | TDD | 范围 |
| --- | --- | --- |
| 未发布 | [style-panel-collapse.md](style-panel-collapse.md) | 画布左侧样式面板收起，尚未实现，对应 [PRD 006](../prd/006-style-panel-collapse.md)。 |
| 0.0.7 | [drag-move-and-style-panel.md](drag-move-and-style-panel.md) | 侧栏与文件列表的拖拽移动，对应 [PRD 005](../prd/005-drag-move-and-style-panel.md)。 |
| 0.0.6 | [file-list-order-and-rename.md](file-list-order-and-rename.md) | 文件列表按修改时间排列，以及新建后的就地重命名，对应 [PRD 004](../prd/004-file-list-order-and-rename.md)。 |
| 0.0.4 | [liquid-glass-shell.md](liquid-glass-shell.md) | Liquid Glass 壳层、原生顶部绘图工具栏、全高画布、工作区切换和统一右键菜单，对应 [产品需求基线](../prd/baseline.md)。 |
| 0.0.5 | [update-delivery.md](update-delivery.md) | Markdown 更新说明、先代理后直连的下载，以及脱离进程的退出替换，对应 [产品需求基线](../prd/baseline.md)。 |
| 0.0.3 | [v0.0.3-2026-12-03.md](v0.0.3-2026-12-03.md) | 画布场景恢复、加载失败后的恢复，以及每个已保存文件一个会话，对应 [产品需求基线](../prd/baseline.md)。 |
| 0.0.2 | [v0.0.2-2026-12-02.md](v0.0.2-2026-12-02.md) | 工作区壳层、记住的字体和文件引用，对应 [产品需求基线](../prd/baseline.md)。 |
| 0.0.1 | [v0.0.1-2026-12-01.md](v0.0.1-2026-12-01.md) | 原生壳层、回环画布、文件即真相的同步和博客导出，对应 [产品需求基线](../prd/baseline.md)。 |

## 怎样写技术设计

文件名用 `topic.md`。文档头写上「状态」和「版本」。用「需求」链接 PRD，用「依据」链接适用的 ADR。正文覆盖下面三项。

- **实现边界。** 写明哪些模块读写数据、状态如何转移，以及哪些接口必须保持兼容。
- **失败与恢复。** 写明失败时用户看到什么，以及重试、中断或迁移之后数据处于什么状态。
- **验证。** 写明保护每条关键边界的测试、在运行中的应用里要观察的行为，以及怎样算通过。

过程文档只写中文，规则见 [项目文档](../README.md)。
