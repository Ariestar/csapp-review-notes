// ============================================================
//  计算机系统导论（下）复习笔记 —— CSAPP 第 7–12 章
//  编译：typst compile main.typ
//  作者：wolllf (https://github.com/Ariestar)
// ============================================================

#set document(title: "计算机系统导论（下）复习笔记（CSAPP 第 7–12 章）", author: "wolllf (https://github.com/Ariestar)")
#set page(
  paper: "a4",
  margin: (x: 1.88cm, y: 2.05cm),
  numbering: "1",
  header: context {
    set text(size: 8pt, fill: rgb("#7A8699"))
    grid(
      columns: (1fr, auto),
      align: (left, right),
      [计算机系统导论（下）· CSAPP 第 7–12 章复习笔记],
      [武汉大学 · 2026 秋],
    )
    v(-0.35em)
    line(length: 100%, stroke: 0.4pt + rgb("#C9D3E0"))
  },
  footer: context {
    set text(size: 8.5pt, fill: rgb("#7A8699"))
    align(center)[#counter(page).display()]
  },
)
#set text(font: ("Times New Roman", "SimSun"), size: 10pt, lang: "zh", region: "cn")
#set par(
  justify: true,
  leading: 0.70em,
  spacing: 0.90em,
  first-line-indent: (amount: 2em, all: false),
)
#set heading(numbering: none)
#show heading.where(level: 1): it => {
  pagebreak(weak: true)
  block(above: 1.2em, below: 0.75em)[
    #line(length: 100%, stroke: 1.2pt + rgb("#1F3864"))
    #v(0.3em)
    #text(size: 17.5pt, weight: "bold", fill: rgb("#1F3864"), font: ("Microsoft YaHei", "SimHei"))[#it.body]
  ]
}
#show heading.where(level: 2): set text(size: 12.2pt, weight: "bold", fill: rgb("#1F3864"), font: ("Microsoft YaHei", "SimHei"))
#show heading.where(level: 3): set text(size: 10.4pt, weight: "bold", fill: rgb("#2E5C8A"), font: ("Microsoft YaHei", "SimHei"))
#show outline.entry.where(level: 1): set text(weight: "bold", fill: rgb("#1F3864"))

// 代码块样式：等宽字体 + 浅底 + 左侧色条
#show raw: set text(font: ("Consolas", "Cascadia Mono", "SimSun"), size: 8.1pt)
#show raw.where(block: true): it => block(
  width: 100%, breakable: true, above: 0.42em, below: 0.42em,
  fill: rgb("#F7F9FC"), stroke: (left: 2.2pt + rgb("#2E5C8A")),
  inset: (x: 0.65em, y: 0.38em), radius: (right: 2pt),
  [#it],
)
// 表格统一样式
#set table(stroke: 0.4pt + rgb("#C9D3E0"), inset: 3.2pt)

#import "template.typ": *

#let pg(l) = context counter(page).at(l).first()

// ---------- 封面 ----------
#page(header: none, footer: none)[
  #v(1.9cm)
  #align(center)[
    #text(size: 13pt, fill: blue, font: ("Microsoft YaHei", "SimHei"))[武汉大学 · 计算机系统导论（下）]
    #v(1.0em)
    #line(length: 72%, stroke: 1.5pt + navy)
    #v(0.95em)
    #text(size: 28pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[CSAPP 第 7–12 章复习笔记]
    #v(0.6em)
    #text(size: 10.5pt, fill: blue)[链接 · 异常控制流 · 虚拟内存 · 系统级 I/O · 网络编程 · 并发编程]
    #v(0.55em)
    #text(size: 9.5pt, fill: rgb("#5B6B80"))[主笔记（速通/主线/深挖）＋ 作业精讲 ＋ 模拟卷三册配套]
    #v(0.9em)
    #line(length: 72%, stroke: 1.5pt + navy)
  ]
  #v(1.55cm)
  #align(center)[
    #block(
      width: 84%, fill: rgb("#F3F6FA"), stroke: 0.5pt + rgb("#C9D3E0"),
      inset: 1.05em, radius: 4pt,
    )[
      #set par(first-line-indent: 0em)
      #text(size: 9.8pt)[
        按武汉大学 2026 秋季学期课件（第 7–12 章 15 个 PPT）、课后作业、六个上机实验与 CS:APP 中文 GitBook 整理。
        主笔记只保留#strong[概念机制 + 方法套路 + 代表例题]，每章统一「章首导航 → 结论先行 → 必算模板 → 代表例题 → 章末速记/自测」；
        作业全解拆为《作业精讲》，限时训练见《模拟考题与详解》，重复内容不在三册间复述。
      ]
    ]
  ]
  #v(4.7cm)
  #align(center)[
    #text(size: 10.5pt, fill: rgb("#7A8699"))[2026 年 12 月]
    #v(0.4em)
    #text(size: 10pt, fill: rgb("#7A8699"))[整理：wolllf  ·  GitHub：#link("https://github.com/Ariestar")[github.com/Ariestar]  ·  GitCafe：#link("https://git.cafe/ariestar")[git.cafe/ariestar]]
  ]
]

// ---------- 目录 ----------
#pagebreak()
#outline(title: [目 录], depth: 2, indent: auto)

// ---------- 如何使用本笔记 ----------
#pagebreak()
#block(above: 0.3em, below: 0.8em)[
  #text(size: 19pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[如何使用本笔记]
  #v(0.25em)
  #line(length: 100%, stroke: 1.2pt + navy)
]

#table(
  columns: (1.15fr, 1.1fr, 3.25fr),
  align: (left, center, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([册子], [文件], [定位 / 怎么用]),
  [主笔记], [`main.pdf`], [本册。概念机制 + 方法套路 + 代表例题；每章开头有导航/考试映射，结尾有一页速记 + 题型索引 + 5 道自测],
  [作业精讲], [`作业精讲.pdf`], [`hwk/` 全部作业题（7.6–7.13、8.9–8.23、9.11–9.19、10.6–10.10+kilo、11.6–11.10、12.16–12.30）逐题解答；主笔记正文只留代表题],
  [模拟卷], [`模拟考题与详解.pdf`], [题型套路总表 + 10 道随堂练 + A/B 两套 100 分模拟卷（附评分点）；考前一周限时做],
)

#method("四条阅读路线（页码为动态引用）")[
  + #strong[15 分钟速通（考前/课前）]：每章只看章首「核心问题 + 考试映射」、章末「一页速记 + 5 道自测」，卡住再跳到对应「方法」框与例题。章起始页：第 7 章 #pg(<ch7>) · 第 8 章 #pg(<ch8>) · 第 9 章 #pg(<ch9>) · 第 10 章 #pg(<ch10>) · 第 11 章 #pg(<ch11>) · 第 12 章 #pg(<ch12>)；速记表见附录 #pg(<appendix>)。
  + #strong[2 小时主线（第一轮复习）]：按「章首映射 3 min → 方法套路 10 min → 代表例题 8 min → 章末自测 4 min」推进每章；跳过标 #lext 的内容和长代码，只在需要时查附录 A（对比表）与附录 D（易错点）。时间建议：第 7 章 15 min，第 8–9 章各 28 min，第 10 章 16 min，第 11 章 18 min，第 12 章 25 min。
  + #strong[半天深挖（完全掌握）]：主线 + 读「理解/为什么」与机制段 → 做章末 5 题 → 打开《作业精讲》做对应章作业（只看题，独立做完再对答案）→ 做《模拟考题与详解》A 卷并核对评分点 → 错题回到本章「易错」与附录 D。
  + #strong[考前 30 分钟（最后一遍）]：附录 E「考前速记」→ 六章章末「一页速记」→ 附录 D「高频易错点」→ 附录 A 的易混对比表 → 模拟卷错题。
]

#table(
  columns: (auto, 1fr),
  align: (left, left),
  stroke: none,
  inset: (x: 0.3em, y: 0.25em),
  [#lmust], [必背定义/结论/规则——先记结论，再理解为什么],
  [#lcalc], [必算题型——固定模板 + 检查项，考场直接套],
  [#lprove], [必证/必解释——用机制或反例说明因果，不是死记],
  [#lunder], [理解/扩展——建立直觉与真实系统联系，不占主线时间],
  [#lerr], [易错/条件失效——红色加粗标出成立条件与反例],
)

#note("标注与省略约定")[
  #hl[黄色底纹]＝必背结论/关键句；#key[红色加粗]＝易错点/成立条件；代码块只保留与考点相关的关键行，省略号 `...` 表示删去的无关初始化/打印；完整可运行示例见课件、实验源码与《作业精讲》。章末自测答案以小字放在题后，先遮住答案做。
]

// ---------- 总览 ----------
#pagebreak()
#block(above: 0.5em, below: 0.8em)[
  #text(size: 19pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[总览：六章一张图]
  #v(0.25em)
  #line(length: 100%, stroke: 1.2pt + navy)
]

#table(
  columns: (0.62fr, 1.12fr, 1.5fr, 1.85fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([章], [核心对象], [关键机制], [回答的问题]),
  [7 链接], [目标文件 ELF / 符号], [符号解析、重定位、静态库、共享库、打桩], [多个 `.o` 如何合成一个可执行文件？],
  [8 ECF], [异常 / 进程 / 信号], [异常表、fork/execve/waitpid、信号处理、setjmp/longjmp、进程图], [程序如何响应事件、创建和终止进程？],
  [9 虚拟内存], [页 / 页表 / 堆块], [地址翻译、TLB、多级页表、mmap、COW、malloc 分配器], [连续地址空间从哪来？malloc 如何管堆？],
  [10 系统级 I/O], [文件描述符 / 打开文件], [open/read/write、RIO、三张表、dup2 重定向、stdio 缓冲], [进程怎样读写文件和设备？],
  [11 网络编程], [套接字 / HTTP], [客户端-服务器、socket API、getaddrinfo、HTTP、Tiny], [跨主机进程如何通信？Web 服务器怎么写？],
  [12 并发编程], [线程 / 信号量], [三种并发范式、pthread、互斥与同步、生产者-消费者、并行加速], [如何同时服务多个任务并保证正确与高效？],
)

#method("三条主线（所有题都挂在上面）")[
  + #strong[“地址”主线]：符号地址（重定位）→ 虚拟地址（页表翻译）→ 文件偏移（`lseek/mmap`）→ 网络端点（IP:port）。每一层都在回答“这个名字最终指向哪里”。
  + #strong[“控制流”主线]：顺序指令 → 跳转/调用 → 异常与中断 → 进程与上下文切换 → fork/execve → 信号与 `longjmp` → 线程与同步。ECF 是“打破顺序执行”的统一框架。
  + #strong[“资源”主线]：堆块（malloc/free）、文件描述符（fd 表 → 打开文件表 → v-node）、进程/线程、套接字、信号量。编程题都在考“谁拥有、谁共享、谁释放”。
]

#insight("这门课到底在讲什么")[
  程序运行需要三样东西：#hl[一个地址空间（第 9 章）]、#hl[一种控制执行顺序的机制（第 8、12 章）]、#hl[与外部世界交换数据的方式（第 10、11 章）]；第 7 章的链接把“源代码世界”接进运行时入口。
  六章合起来，就是一个 `hello` 程序从被链接、被加载、被调度、读写文件、联网服务，到多线程并行的全生命周期。
]

#method("做系统题的通用四步")[
  + #strong[画资源图]：进程图、进度图、页表、三张表（fd 表/打开文件表/v-node 表）、TCP 端点。图对，题对一半。
  + #strong[标共享与边界]：哪些变量/描述符共享？临界区在哪？对齐要求？地址多少位、页多大、偏移占几位？
  + #strong[套模板]：每章「方法」框给出固定步骤；计算题先列符号（$N=2^n, M=2^m, P=2^p$）再代公式。
  + #strong[反验]：重定位用“下一条指令地址 + 偏移 = 目标地址”；地址翻译检查 VPO = PPO；信号量检查 $s >= 0$；分配器检查 8/16 字节对齐。
]

#include "ch7.typ"
#include "ch8.typ"
#include "ch9.typ"
#include "ch10.typ"
#include "ch11.typ"
#include "ch12.typ"
#include "appendix.typ"
