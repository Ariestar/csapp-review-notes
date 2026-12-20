# 计算机系统导论（下）复习笔记（CSAPP 第 7–12 章）

作者：**wolllf** — <https://github.com/Ariestar>

按武汉大学 2026 秋季学期《计算机系统导论（下）》课件（第 7–12 章共 15 个 PPT）、课后作业、六个上机实验与 CS:APP 中文版 GitBook 整理，Typst 0.15 排版，共 **93 页**（模拟考题另 14 页）。

- GitCafe：<https://git.cafe/ariestar/csapp-review-notes>
- GitHub：<https://github.com/Ariestar/csapp-review-notes>

## 内容

- **第 7 章 链接**：链接过程与工具链、ELF 各节、符号分类与 `.symtab`、强弱符号规则与链接器 puzzle、重定位（`R_X86_64_PC32` / `R_X86_64_32` 计算与反验）、静态库与命令行顺序、加载时/运行时共享库、PIC、库打桩三种方式。
- **第 8 章 异常控制流**：中断/陷阱/故障/终止、系统调用与缺页、进程抽象与并发、上下文切换、`fork`/`waitpid`/`execve`、进程图与拓扑排序、进程状态与僵尸/孤儿、信号（pending/blocked、不排队、进程组、G0–G5、`sigaction`、`sigprocmask`/`sigsuspend`）、`setjmp/longjmp`、实验 msh。
- **第 9 章 虚拟内存**：地址空间、VM 作为缓存/内存管理/保护、页表与 TLB、多级页表、端到端地址翻译（含经典 14 位示例）、Core i7/Linux 内存系统、`mmap`/共享对象/COW、`fork`/`execve` 的 VM 视角、`malloc` 分配器（隐式/显式/分离空闲链表、边界标记、四种合并、GC、七类内存错误）、实验 malloclab。
- **第 10 章 系统级 I/O**：Unix I/O、文件类型与目录、`open/read/write/close/lseek`、短读与 RIO、`stat` 元数据、三张表与 `fork`/`dup2` 重定向、标准 I/O 缓冲、三种 I/O 对比、kilo 源码阅读。
- **第 11 章 网络编程**：客户端-服务器模型、LAN/WAN/路由与封装、IP/DNS/端口/连接、套接字地址与 API（`socket/bind/listen/accept/connect`）、`getaddrinfo` 与 `open_clientfd/open_listenfd`、echo 服务器、HTTP 报文/状态码/1.0 vs 1.1/chunked、Tiny 与 CGI、并发 HTTP 静态服务器实验。
- **第 12 章 并发编程**：三种并发服务器、线程模型与 Pthreads、共享变量、`badcnt` 与进度图、信号量/互斥、生产者-消费者 `sbuf`、读者-写者、预线程化服务器、线程安全四类与可重入、竞争与死锁分析、psum 三版本、加速比/效率/Amdahl 定律、并行快排、内存一致性、实验 psum/matmul。
- **每章统一结构**：本章主线、知识网络/重点分级表、理解（insight）、方法套路卡、扩展、典型例题与详细讲解、易错点。
- **作业题精讲**：第 7–12 章 `hwk/` 全部作业题（7.6–7.13、8.9–8.23、9.11–9.19、10.6–10.10 + kilo、11.6–11.10、12.16–12.30）逐题给出思路与答案。
- **附录**：跨章对比速查表（静态/动态/运行时链接、进程 vs 线程、三种空闲链表、迭代 vs 并发服务器、psum 三版本）、核心函数/系统调用速查、公式与常量、60 条高频易错点、考前 30 分钟速记、复习路线与实验索引、术语中英对照。
- **模拟考题与详解**：题型套路总结（总决策表 + 9 类套路）、10 道随堂练及详解、A/B 两套 100 分模拟卷及详细解答/评分要点。

## 标注约定

- 黄色底纹高亮：必背结论 / 关键句；
- 红色加粗：易错点 / 成立条件 / 陷阱；
- `★★★` 必考、`★★` 常考、`★` 理解即可；
- 提示框：定义 / 结论 / 例 / 注 / 易错 / 理解 / 方法 / 扩展 / 重点。

## 编译

```bash
typst compile main.typ                    # 生成 main.pdf（主构建产物，93 页）
typst compile 模拟考题.typ 模拟考题与详解.pdf  # 生成模拟卷（14 页）
```

依赖：Typst 0.15+；字体使用 Times New Roman / SimSun / Microsoft YaHei / Consolas（Windows 自带）。

## 文件

| 文件 | 说明 |
|:--|:--|
| `main.typ` | 样式、封面、目录、总览、章节装配 |
| `template.typ` | 定义 / 结论 / 例题 / 方法 / 理解 / 扩展 / 易错 / 图示框等组件 |
| `ch7.typ` – `ch12.typ` | 第 7–12 章正文 |
| `homework.typ` | 第 7–12 章作业题精讲 |
| `appendix.typ` | 对比速查表、函数速查、公式常量、60 条易错点、考前速记、复习路线、术语表 |
| `模拟考题.typ` / `模拟考题与详解.pdf` | 题型套路 + 10 道随堂练 + A/B 两卷模拟题与详解（14 页） |
| `main.pdf` | 编译产物（93 页，唯一主构建产物） |

## 说明

- 本地课件、作业、实验是主线；CS:APP 中文版 GitBook（7 Linking、8 Exceptional Control Flow、9 Virtual Memory、10 System-Level I/O、11 Network Programming、12 Concurrent Programming）用于统一术语、补全表述与细节（如“分离编译”“加载时/运行时链接”“虚拟内存作为缓存/管理/保护工具”等）。
- 课件第 9 章 Example #3 与 #2 的 VA 均为 `0x0020`（结果一致），笔记中如实注明；重定位类型以 ELF 规范与 CS:APP 为准（课件备注中 `R_X86_64_32` 与 `R_X86_64_PC32` 的“绝对/相对”说明写反，正文已纠正）。
- `count` 等零初始化静态变量按教材归入 `.data`，正文注明实际编译器常放入 `.bss`；作业 12.30 的改写方案与 12.28 的 V 顺序结论均以进度图/等待图论证。
- 编译后已用 `pypdf` 提取 `main.pdf` 与 `模拟考题与详解.pdf` 文本检查：无 `$`、`^`、`frac` 等公式渲染残留（`_`、`\` 仅出现在 C/Python 标识符、转义字符与命令示例中）。
