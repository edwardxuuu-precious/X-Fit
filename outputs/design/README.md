# 设计产出

三个旧目录按 [结构重构需求](../../docs/requirements/2026-11-10/112544_project-structure-cleanup.md)实际归并，原209个文件保留。当前App交付和验收状态从[事实索引](../../docs/operations/事实与内容索引.md)定位，不用旧浏览器原型代替原生效果。

| 目录 | 原目录 | 内容 |
|---|---|---|
| [previews/](previews/) | outputs/ui-preview | 44个原文件，界面预览与接受记录 |
| [iterations/](iterations/) | outputs/ui-redesign | 159个原文件，分轮设计与截图 |
| [prototypes/](prototypes/) | outputs/prototypes | 6个原文件，浏览器原型 |

树内资源路径保持；跨目录链接已迁移。两个serve.py继续从自身目录提供文件。HTML中的动态模板占位符保留为代码，不作为静态文件路径改写。当前链接检查与正文差异记录见[唯一结果](../refactoring/20261110-project-structure/result.json)。
