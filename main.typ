// ============================================================
//  计算机系统导论（下）复习笔记 —— CSAPP 第 7–12 章
//  编译：typst compile main.typ
//  作者：wolllf (https://github.com/Ariestar)
// ============================================================

#set document(title: "计算机系统导论（下）复习笔记（CSAPP 第 7–12 章）", author: "wolllf (https://github.com/Ariestar)")
#set page(
  paper: "a4",
  margin: (x: 2.05cm, y: 2.3cm),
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
#set text(font: ("Times New Roman", "SimSun"), size: 10.4pt, lang: "zh", region: "cn")
#set par(
  justify: true,
  leading: 0.76em,
  spacing: 1.0em,
  first-line-indent: (amount: 2em, all: false),
)
#set heading(numbering: none)
#show heading.where(level: 1): it => {
  pagebreak(weak: true)
  block(above: 1.5em, below: 0.9em)[
    #line(length: 100%, stroke: 1.2pt + rgb("#1F3864"))
    #v(0.35em)
    #text(size: 18.5pt, weight: "bold", fill: rgb("#1F3864"), font: ("Microsoft YaHei", "SimHei"))[#it.body]
  ]
}
#show heading.where(level: 2): set text(size: 12.8pt, weight: "bold", fill: rgb("#1F3864"), font: ("Microsoft YaHei", "SimHei"))
#show heading.where(level: 3): set text(size: 10.8pt, weight: "bold", fill: rgb("#2E5C8A"), font: ("Microsoft YaHei", "SimHei"))
#show outline.entry.where(level: 1): set text(weight: "bold", fill: rgb("#1F3864"))

// 代码块样式：等宽字体 + 浅底 + 左侧色条
#show raw: set text(font: ("Consolas", "Cascadia Mono", "SimSun"), size: 8.6pt)
#show raw.where(block: true): it => block(
  width: 100%, breakable: true, above: 0.55em, below: 0.55em,
  fill: rgb("#F7F9FC"), stroke: (left: 2.5pt + rgb("#2E5C8A")),
  inset: (x: 0.7em, y: 0.45em), radius: (right: 2pt),
  [#it],
)
// 表格统一样式
#set table(stroke: 0.4pt + rgb("#C9D3E0"), inset: 4pt)

#import "template.typ": *

// ---------- 封面 ----------
#page(header: none, footer: none)[
  #v(2.0cm)
  #align(center)[
    #text(size: 13pt, fill: blue, font: ("Microsoft YaHei", "SimHei"))[武汉大学 · 计算机系统导论（下）]
    #v(1.1em)
    #line(length: 72%, stroke: 1.5pt + navy)
    #v(1.0em)
    #text(size: 28pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[CSAPP 第 7–12 章复习笔记]
    #v(0.65em)
    #text(size: 10.5pt, fill: blue)[链接 · 异常控制流 · 虚拟内存 · 系统级 I/O · 网络编程 · 并发编程]
    #v(1.0em)
    #line(length: 72%, stroke: 1.5pt + navy)
  ]
  #v(1.7cm)
  #align(center)[
    #block(
      width: 84%, fill: rgb("#F3F6FA"), stroke: 0.5pt + rgb("#C9D3E0"),
      inset: 1.15em, radius: 4pt,
    )[
      #set par(first-line-indent: 0em)
      #text(size: 10pt)[
        本笔记按 2026 秋季学期《计算机系统导论（下）》课件（第 7–12 章共 15 个 PPT）、课后作业、六个上机实验与 CS:APP 中文版 GitBook 整理。
        覆盖课件全部概念、图例、例题与代码；每章含知识网络与重点分级、理解、方法套路、扩展、典型例题与易错点；
        书末附作业题全解、实验精讲、对比速查表与 A/B 两套模拟卷。
      ]
    ]
  ]
  #v(4.6cm)
  #align(center)[
    #text(size: 10.5pt, fill: rgb("#7A8699"))[2026 年 12 月]
    #v(0.4em)
    #text(size: 10pt, fill: rgb("#7A8699"))[整理：wolllf  ·  GitHub：#link("https://github.com/Ariestar")[github.com/Ariestar]  ·  GitCafe：#link("https://git.cafe/ariestar")[git.cafe/ariestar]]
  ]
]

// ---------- 目录 ----------
#pagebreak()
#outline(title: [目 录], depth: 2, indent: auto)

// ---------- 总览 ----------
#pagebreak()
#block(above: 1em, below: 1em)[
  #text(size: 20pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[总览：六章一张图]
  #v(0.3em)
  #line(length: 100%, stroke: 1.2pt + navy)
]

#table(
  columns: (0.62fr, 1.15fr, 1.45fr, 1.85fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([章], [核心对象], [关键机制], [回答的问题]),
  [7 链接], [目标文件 ELF / 符号], [符号解析、重定位、静态库、共享库、打桩], [多个 `.o` 如何合成一个可执行文件？],
  [8 ECF], [异常 / 进程 / 信号], [异常表、fork/execve/waitpid、信号处理、setjmp/longjmp、进程图], [程序如何响应外部事件、创建和终止进程？],
  [9 虚拟内存], [页 / 页表 / 堆块], [地址翻译、TLB、多级页表、mmap、COW、malloc 分配器], [巨大的连续地址空间从哪来？malloc 如何管理堆？],
  [10 系统级 I/O], [文件描述符 / 打开文件], [open/read/write/close、RIO、描述符表、重定向、stdio 缓冲], [进程怎样读写文件和设备？],
  [11 网络编程], [套接字 / HTTP], [客户端-服务器、socket API、getaddrinfo、HTTP 报文、Tiny], [跨主机进程如何通信？Web 服务器怎么写？],
  [12 并发编程], [线程 / 信号量], [三种并发范式、pthread、互斥与同步、生产者-消费者、线程安全、并行加速], [如何同时服务多个任务并保证正确与高效？],
)

#method("三条主线（所有题都挂在上面）")[
  + #strong[“地址”主线]：符号地址（链接时的重定位）$arrow$ 虚拟地址（页表翻译成物理地址）$arrow$ 文件偏移（`lseek`/`mmap`）$arrow$ 网络端点（IP:port）。每一层都在回答“这个名字最终指向哪里”。
  + #strong[“控制流”主线]：顺序指令 $arrow$ 跳转/调用 $arrow$ 异常与中断 $arrow$ 进程与上下文切换 $arrow$ fork/execve $arrow$ 信号与 `longjmp` $arrow$ 线程与同步。ECF 是“打破顺序执行”的统一框架。
  + #strong[“资源”主线]：堆块（malloc/free）、文件描述符（fd 表 → 打开文件表 → v-node）、进程/线程、套接字、信号量。几乎所有编程题都在考“谁拥有、谁共享、谁释放”。
]

#exam("重点分级说明")[
  #lvl("★★★") #strong[必考]：符号解析与强弱符号、PC 相对重定位计算、fork 进程图/输出个数、waitpid 与 execve、信号的 pending/blocked 与处理、页表/TLB 地址翻译计算、隐式链表块格式与合并、fd 表与 dup2、socket 调用顺序与 HTTP 报文、竞争条件与信号量互斥、生产者-消费者、死锁。
  #lvl("★★") #strong[常考]：ELF 各节、静态库链接顺序、共享库加载时/运行时链接、库打桩三种方式、进程状态与回收、`sigprocmask`/`sigsuspend`、`setjmp/longjmp`、多级页表、`mmap` 与 COW、显式空闲链表、RIO 与短读、stat 元数据、DNS 与端口、getaddrinfo、HTTP/1.1 chunked、三种并发服务器、Amdahl 定律、内存一致性。
  #lvl("★") #strong[理解即可]：Core i7 具体参数、伙伴系统、保守 GC、并行快速排序、代理服务器、HTTP 历史。
]

#note("标注约定（图例）")[
  #hl[黄色底纹高亮]：必背结论、关键定义、做题默认第一步；#key[红色加粗]：易错点、成立条件、陷阱；#lvl("★★★")：必考，★★：常考，★：理解即可。
  标题带「理解」的是概念本质，带「方法」的是步骤化套路卡，带「扩展」的是与真实系统/后续课程的联系，带「易错」的是扣分点。
]

#method("做系统题的通用四步")[
  + #strong[先画资源图]：进程图、进度图、页表、三张表（fd 表 / 打开文件表 / v-node 表）、TCP 状态图。图画对，题就做对一半。
  + #strong[再标共享与边界]：哪些变量/描述符共享？临界区在哪？对齐要求是什么？地址多少位、页多大、偏移占几位？
  + #strong[套固定模板]：每章“方法”框给出步骤；计算题先列符号表（$N=2^n, M=2^m, P=2^p$）再代公式。
  + #strong[回代验算]：重定位用「下一条指令地址 + 偏移 = 目标地址」反验；地址翻译检查 VPO = PPO；信号量检查不变量 $s >= 0$；分配器检查 8/16 字节对齐。
]

#insight("这门课到底在讲什么")[
  程序运行需要三样东西：#hl[一个地址空间（第 9 章）]、#hl[一种控制执行顺序的机制（第 8、12 章）]、#hl[与外部世界交换数据的方式（第 10、11 章）]；
  而第 7 章的链接，是把“源代码世界”接进这个运行时的入口。六章合起来，就是“一个 `hello` 程序从被链接、被加载、被调度、读写文件、联网服务，到多线程并行”的全生命周期。
]

#include "ch7.typ"
#include "ch8.typ"
#include "ch9.typ"
#include "ch10.typ"
#include "ch11.typ"
#include "ch12.typ"
#include "homework.typ"
#include "appendix.typ"
