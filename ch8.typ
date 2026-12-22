#import "template.typ": *

= 第 8 章 异常控制流（ECF） <ch8>

#chhead(
  [程序如何响应外部/内部事件？进程如何创建、执行、回收，信号如何异步打断？],
  [事件 $->$ #hl[异常表] $->$ 内核 handler（返回下一条 / 重执行 / 终止）；#hl[进程] = 逻辑控制流 + 私有地址空间 $->$ `fork/execve/waitpid` $->$ 进程图；#hl[信号]（pending/blocked $->$ handler）；`setjmp/longjmp` 跨栈跳转],
  [异常四类与返回点、进程三状态、`fork/execve/waitpid` 语义、信号 pending/blocked 与不排队、G0–G5、`setjmp/longjmp` 返回值],
  [fork 输出次数、进程图与拓扑排序、`waitpid` 状态宏判断、信号发送/接收轨迹（`pending & ~blocked`）],
  [用竞争窗口解释 `addjob` 竞争与 `while(!flag) pause()` 漏洞；证明信号不能计数、`waitpid` 循环回收必要],
  [进程组与作业控制（Ctrl-C/Ctrl-Z）、`sigsuspend`、`sigaction` 可移植性、实验 msh 超时 `siglongjmp`],
  [第 3 章栈帧/PC/寄存器；第 10 章 fd 共享（进程控制后常用）；C 指针/数组]
)

#thm("一句话结论")[
  异常是#hl[控制流向内核的转移]。四类：#hl[中断]（异步，外部事件，返回下一条）、#hl[陷阱]（同步有意，系统调用，返回下一条）、#hl[故障]（同步无意可恢复，返回并#key[重执行当前指令]或终止）、#hl[终止]（不可恢复，不返回）。
]




== 8.1 ECF 概览与异常

=== 控制流与异常

#defn("控制流（Control Flow）")[
  处理器从启动到关机，只是逐条读取并执行指令序列，这个序列称为处理器的#strong[控制流]。到目前为止改变控制流只有两种机制：跳转/分支、调用/返回——它们只响应#hl[程序状态]的变化，无法响应#hl[系统状态]的变化（磁盘/网络数据到达、除零、用户按 Ctrl-C、定时器到期）。因此系统需要#strong[异常控制流（Exceptional Control Flow, ECF）]。
]

#table(
  columns: (0.95fr, 1.35fr, 1.6fr, 1.25fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([层级], [机制], [实现者], [作用范围]),
  [底层], [异常（Exceptions）], [硬件 + 操作系统内核], [改变控制流以响应系统事件],
  [高层], [进程上下文切换], [内核软件 + 硬件定时器], [多任务并发、切换进程],
  [高层], [信号（Signals）], [内核软件 + 应用软件], [进程间异步通知],
  [高层], [非本地跳转], [C 运行时库（`setjmp/longjmp`）], [进程内跨函数跳转],
)

#defn("异常（Exception）")[
  异常是#hl[控制流向操作系统内核的转移]，以响应某个事件（处理器状态的变化）。内核是操作系统常驻内存的部分。事件例子：除零、算术溢出、缺页、I/O 请求完成、按 Ctrl-C。
]

#figbox("图 8-1 异常的处理流程")[
  #align(center)[
    #text(size: 9.2pt)[用户代码执行 `I_current` $->$ 发生事件 $->$ 控制转移到内核的#hl[异常处理程序] $->$ 处理后：#hl[返回 `I_current` 重新执行] / #hl[返回 `I_next` 下一条指令] / #hl[终止（abort）]]
  ]
  #align(center)[#text(size: 8.8pt, fill: rgb("#7A8699"))[每条可能产生异常的指令都可能成为 `I_current`；页面错误类故障恢复后通常#key[重新执行引起故障的指令]。]]
]

#defn("异常表（Exception Table）")[
  每种事件类型有唯一的#hl[异常号 $k$]；$k$ 是#hl[异常表（中断向量表）]的索引。异常表第 $k$ 项存放异常 $k$ 的处理程序入口地址；异常 $k$ 发生时，内核调用处理程序 $k$。异常号由处理器设计者分配（0–31 为处理器异常，32–255 为操作系统定义的陷阱/中断）。
]

=== 异常的四种类别（必考）

#table(
  columns: (0.8fr, 0.85fr, 0.85fr, 1.45fr, 1.95fr),
  align: (left, center, center, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([类别], [类别性质], [同步/异步], [处理后返回], [典型例子]),
  [中断 Interrupt], [外部事件], [异步], [返回下一条指令 `I_next`], [定时器中断（每几 ms）、I/O 中断、Ctrl-C、网络包到达、磁盘数据到达],
  [陷阱 Trap], [有意为之], [同步], [返回下一条指令 `I_next`], [系统调用、断点陷阱、特殊指令],
  [故障 Fault], [无意但可能可恢复], [同步], [重新执行当前指令 `I_current`，或终止], [缺页异常（可恢复）、保护故障（不可恢复）、浮点异常],
  [终止 Abort], [无意且不可恢复], [同步], [终止当前程序], [非法指令、奇偶校验错误、机器检查],
)

#note("异步 vs 同步")[
  #hl[异步]：由处理器#key[外部]的事件触发，与当前执行的指令无关（如键盘中断）；#hl[同步]：由当前指令的执行#key[直接导致]（如除以零、缺页）。中断由处理器中断引脚上的信号触发，处理程序返回后执行#hl[下一条]指令；陷阱和故障由执行指令引起。\
]

#example("系统调用（陷阱）：open 函数背后的 `syscall`")[
  #strong[题目]：x86-64 每个系统调用有唯一 ID（`read`=0、`write`=1、`open`=2、`close`=3、`stat`=4、`fork`=57、`execve`=59、`_exit`=60、`kill`=62）。下列是 `__open` 的汇编片段。说明 `%eax`、`syscall`、参数寄存器与 `%rax` 返回值各自约定，以及返回值在什么范围时表示错误、如何对应 `errno`。
  ```asm
  00000000000e5d70 <__open>:
      ...
  e5d79:  b8 02 00 00 00    mov    0x2,%eax     # open 的系统调用号 2
  e5d7e:  0f 05             syscall              # 返回值在 %rax
  e5d80:  48 3d 01 f0 ff ff cmp    0xfffffffffffff001,%rax
  ...
  e5dfa:  c3                retq
  ```
  约定：`%rax` 放系统调用号；参数依次放 `%rdi, %rsi, %rdx, %r10, %r8, %r9`；返回值放 `%rax`，若为 $-4095$ 到 $-1$ 的负数表示错误（对应 `errno` 的负值）。用户调用 `open()` $->$ 调 `__open`（libc 包装）$->$ 执行 `syscall` 指令触发陷阱 $->$ 内核执行系统调用处理程序 $->$ 返回 `I_next`。
]

#example("故障：缺页与非法内存引用")[
  #strong[题目]：已知程序定义 `int a[1000];` 并执行 `a[500] = 13;`，此时该虚拟页在磁盘上。说明触发什么异常、内核做哪些处理、异常返回后执行哪条指令；若改为 `a[5000] = 13;`，缺页处理程序如何判定、向进程发送什么信号、进程如何终止。

  ```c
  int a[1000];
  int main() { a[500] = 13; }
  ```
  写入的页当前在磁盘上 $->$ 触发#hl[缺页异常] $->$ 内核把页从磁盘调入内存、更新页表 $->$ 返回并#key[重新执行] `movl`，这次命中。若改成 `a[5000] = 13;`，地址非法，缺页处理程序判定无效地址 $->$ 向进程发送 `SIGSEGV` $->$ 进程以 “segmentation fault” 终止。这与第 9 章的页表/虚拟内存直接相连。
]

== 8.2 进程与进程控制

=== 进程的抽象

#defn("进程（Process）")[
  进程是#hl[一个正在运行的程序的实例]（instance of a running program），是计算机科学中最深刻的思想之一。进程 ≠ 程序，也 ≠ 处理器。进程给程序提供两个关键抽象：
  + #strong[逻辑控制流]：每个程序好像独占 CPU。由内核的#hl[上下文切换（context switching）]机制实现。
  + #strong[私有地址空间]：每个程序好像独占主存。由内核的#hl[虚拟内存（virtual memory）]机制实现（第 9 章）。
]

#note("多任务的假象与真相")[
  系统同时运行许多进程（浏览器、编辑器、后台监控……）。`top` 显示系统有上百个进程，其中少数活跃，每个有唯一 PID（Process ID）。
  #strong[传统单核现实]：单处理器通过#hl[交错执行（multitasking）]并发运行多个进程；不运行的进程寄存器值保存在内存中；地址空间由虚拟内存管理；#hl[上下文切换]：保存当前寄存器 $->$ 调度下一个进程 $->$ 恢复其寄存器并切换地址空间。
  #strong[现代多核现实]：一颗芯片多个 CPU 核，共享主存与部分缓存，可真正并行执行多个进程；内核负责把进程调度到核上。
]

#defn("并发（Concurrent）与顺序（Sequential）")[
  每个进程是一个逻辑控制流。若两个进程的执行时间#hl[有重叠]，称它们#strong[并发运行]；否则称为#strong[顺序运行]。例：进程 A、B、C 的时间线中 A 与 B、A 与 C 并发，B 与 C 顺序。用户视角可以把并发进程看成在并行推进（虽然单核上物理时间是交错且不重叠的）。
]

#figbox("图 8-2 上下文切换：内核不是独立进程")[
  用户进程 A 执行 $->$ 异常/中断进入内核 $->$ 内核保存 A 的上下文（寄存器、PC 等）$->$ 恢复进程 B 的上下文并切换地址空间 $->$ 返回用户态执行 B $->$ …… 之后反向切回 A。
  #text(size: 8.8pt, fill: rgb("#7A8699"))[关键点：内核是共享的内存驻留 OS 代码，#key[不是单独的进程]，而是“运行在某个现有进程的上下文中”（借用该进程的地址空间与内核栈）。]
]

=== 进程控制：fork / execve / waitpid / exit

#defn("进程的三个状态")[
  + #strong[运行（Running）]：正在执行，或在运行队列中等待被内核调度。
  + #strong[停止（Stopped）]：执行被挂起，在收到 `SIGCONT` 前不会被调度（信号一讲细讲）。
  + #strong[终止（Terminated）]：永久停止。原因：收到默认动作为终止的信号、从 `main` 返回、调用 `exit`。`void exit(int status)` 以退出状态 `status` 终止；惯例正常返回 0，非零表示错误；#key[`exit` 调用一次、永不返回]。
]

#defn("`fork`：创建子进程")[
  `pid_t fork(void)`：父进程创建一个新的运行子进程。#strong[#key[调用一次，返回两次]]：在子进程中返回 0；在父进程中返回子进程的 PID；失败返回 $-1$。子进程几乎是父进程的副本：得到父进程虚拟地址空间的#hl[相同但独立]的副本；得到父进程打开文件描述符的#hl[相同副本]（共享同一个打开文件表项，文件位置共享）；有#hl[不同 PID]。
]

#example("fork.c：一次调用，两个世界")[
  #strong[题目]：给出下列程序的输出并说明原因：`fork` 前 `int x = 1`；子进程分支执行 `printf("child : x=%d\n", ++x); exit(0);`；父进程分支执行 `printf("parent: x=%d\n", --x); exit(0);`。回答：`fork` 调用一次返回几次、父子 `x` 为何不同、父子输出顺序是否确定、若 `fork` 前打开文件父子如何共享。

  ```c
  int main() {
      pid_t fork_return;
      int x = 1;
      fork_return = Fork();
      if (fork_return == 0) {          /* 子进程 */
          printf("child : x=%d\n", ++x);
          exit(0);
      }
      /* 父进程 */
      printf("parent: x=%d\n", --x);
      exit(0);
  }
  ```
  运行结果（顺序可能互换）：`parent: x=0`、`child : x=2`。
  要点：调用一次返回两次；父子并发执行，谁先谁后不可预测；地址空间#hl[复制但独立]，所以 `x` 在两边从 1 开始各自变化，子进程 `++x` 得 2，父进程 `--x` 得 0；共享打开文件（stdout 相同）。
]

#thm("进程图（Process Graph）与拓扑排序")[
  进程图刻画并发语句的#hl[偏序（partial ordering）]：每个顶点是一条语句的执行；有向边 $a -> b$ 表示 $a$ 在 $b$ 之前发生（happens-before）；（fork 产生父子分支）；边可标注变量值，`printf` 顶点标注输出。每条 `printf` 的父分支和子分支都要画。进程图有唯一无入边的起点。
  #key[任一拓扑排序（所有边从左到右）都对应一个可行的全序输出；任何违反边方向的输出都不可行。]
]

#example("两个/嵌套 fork 的进程图与输出（课件 fork2 / fork4 / fork5）")[
  #strong[题目]：对下列三个程序 `fork2`、`fork4`、`fork5`，分别画出进程图，统计 `L0/L1/L2/Bye` 各字符串输出次数与总行数；对 `fork2` 再给出一种可行输出与一种不可行输出，并用进程图的偏序说明理由。

  ```c
  void fork2() {
      printf("L0\n");
      fork();
      printf("L1\n");
      fork();
      printf("Bye\n");
  }
  ```
  第一个 `fork` 后 2 个进程都打印 `L1`；第二个 `fork` 后 4 个进程都打印 `Bye`。总输出：1 个 `L0`、2 个 `L1`、4 个 `Bye`。可行输出例如 `L0 L1 Bye Bye L1 Bye Bye`；#key[不可行]输出例如 `L0 Bye L1 Bye L1 Bye Bye`——第一个 `Bye` 必须在某个 `L1` 之后（因为每条分支都先 `printf("L1")` 再第二次 `fork` 再 `Bye`），第二个 `L1` 必须在第一个 `fork` 之后。用拓扑排序检查。

  `fork4`（父进程里嵌套 fork）：
  ```c
  void fork4() {
      printf("L0\n");
      if (fork() != 0) {              /* 只有父进程进入 */
          printf("L1\n");
          if (fork() != 0) {          /* 仍只有父进程进入 */
              printf("L2\n");
          }
      }
      printf("Bye\n");
  }
  ```
  共三个进程：P0 是原始父进程；第一次 `fork` 产生子进程 P1（`fork()` 返回 0，跳过整个 `if`，直接打印 `Bye`）；P0 进入 `if` 打印 `L1`，第二次 `fork` 产生 P2（P2 跳过内层 `if`，打印 `Bye`）；P0 继续进入内层 `if` 打印 `L2`，最后打印 `Bye`。注意 `printf("L0")` 在 fork 之前只执行一次（终端行缓冲下 `\n` 已刷新，不会复制到子进程缓冲区），所以 `L0` 只出现一次。三条分支：P0: `L0, L1, L2, Bye`；P1: `Bye`；P2: `Bye`。总输出 1×L0、1×L1、1×L2、3×Bye（共 6 行）。

  `fork5`（子进程里嵌套 fork）：
  ```c
  void fork5() {
      printf("L0\n");
      if (fork() == 0) {              /* 只有子进程进入 */
          printf("L1\n");
          if (fork() == 0) {          /* 仍只有子进程进入 */
              printf("L2\n");
          }
      }
      printf("Bye\n");
  }
  ```
  总输出 1×L0、1×L1、1×L2、3×Bye（P0: L0, Bye；P1: L1, Bye；P2: L2, Bye）。
]

#example("僵尸进程（fork7）与孤儿进程（fork8）")[
  #strong[题目]：下列 `fork7` 中子进程打印后 `exit(0)`、父进程无限循环且不回收；`fork8` 中父进程打印后 `exit(0)`、子进程无限循环。分别指出两种情况下谁是僵尸或孤儿、`ps` 中显示什么状态、由谁回收，并说明长期运行的 shell/服务器为何必须回收子进程。

  ```c
  void fork7() {
      if (fork() == 0) {                 /* 子进程很快结束 */
          printf("Terminating Child, PID = %d\n", getpid());
          exit(0);
      } else {
          printf("Running Parent, PID = %d\n", getpid());
          while (1) ;                    /* 父进程不回收也不退出 */
      }
  }
  ```
  子进程终止后仍占内核资源（退出状态、OS 表项），成为#strong[僵尸进程（zombie）]；`ps` 中显示 `<defunct>`。父进程调用 `wait/waitpid` 才会回收（reap）并删除僵尸。若父进程先终止而没回收，子进程成为#strong[孤儿（orphan）]，会被 `init`（PID 1）收养并回收。所以只有长期运行的程序（shell、服务器）必须显式回收子进程。

  `fork8`：父进程退出、子进程无限循环 $->$ 子进程仍活跃（孤儿），必须手动 `kill` 或一直运行。
]

#defn("`wait` 与 `waitpid`：同步与回收")[
  `int wait(int *child_status)`：挂起当前进程，直到#hl[任一子进程]终止；返回终止子进程的 PID；若 `child_status != NULL`，写入终止原因与退出状态。状态用 `wait.h` 宏解析：`WIFEXITED`、`WEXITSTATUS`、`WIFSIGNALED`、`WTERMSIG`、`WIFSTOPPED`、`WSTOPSIG`、`WIFCONTINUED`。\
  `pid_t waitpid(pid_t pid, int *status, int options)`：等待#hl[特定进程] `pid`（`pid>0` 指定进程；`-1` 任意子进程；`0` 同进程组；`<-1` 进程组 `|pid|`）。`options`：`WNOHANG`（没有已终止子进程立即返回 0，不阻塞）、`WUNTRACED`（也报告停止的子进程）、`WCONTINUED`。多个子进程完成时，`wait` 以任意顺序回收。
]

#example("`wait` 同步（fork9 / fork10 / fork11）")[
  #strong[题目]：对下面 `fork9`/`fork10`/`fork11` 程序：`fork9` 子进程打印 `HC` 后 `exit(0)` 终止，父进程打印 `HP` 后 `wait` 再打印 `CT`，最后执行 `printf("Bye")`。给出 `fork9` 的所有可行输出并说明为什么 `HP, CT, Bye, HC` 不可行；说明 `fork10`/`fork11` 回收子进程的顺序与 `wait`/`waitpid` 状态宏用法。

  `fork10`：父进程 `fork` 出 N 个孩子，第 $i$ 个 `exit(100+i)`；父进程每 `wait` 一个就打印 `WIFEXITED/WEXITSTATUS`，回收顺序不确定。`fork11`：父进程用 `waitpid(pid[i], ...)` 按指定顺序（如从 N-1 到 0）等待。
]

#example("`fork` 后共享打开文件：输出文件位置")[
  #strong[题目]：若父子在 `fork` 前打开同一文件（共享同一打开文件表项与文件偏移）：先读 1 字节，再 `fork`，父、子各读 1 字节，先后顺序由调度决定。说明父子各自 `c1`、`c2` 可能是什么值、为什么两个进程的 `c2` 会不同；结合 `sleep(getpid() & 1)` 使两进程错开的程序解释可能的输出组合。
]

=== `execve`：加载并运行新程序

#defn("`execve`")[
  `int execve(char *filename, char *argv[], char *envp[])`：在当前进程中加载并运行可执行文件 `filename`（可以是目标文件，或 `#!interpreter` 开头的脚本，如 `#!/bin/bash`），参数列表 `argv`（惯例 `argv[0]==filename`），环境变量列表 `envp`（`"name=value"` 字符串，如 `USER=droh`）。\
  #hl[覆盖]当前进程的代码、数据、堆、栈；#hl[保留] PID、打开的文件、信号上下文。#strong[#key[调用一次，永不返回]]（除非出错返回 $-1$）。
]

#figbox("图 8-3 新程序开始执行时的栈布局（高地址到低地址）")[
  #table(
    columns: (1.55fr, 1.7fr, 1.4fr),
    align: (left, left, left),
    stroke: none,
    [栈顶（高地址方向）], [以 NULL 结尾的环境变量字符串], [\ \ \ \ ],
    [\ ], [`envp[n-1] ... envp[0]`，`envp[n]=NULL`], [`%rdx` 指向 `envp`],
    [\ ], [以 NULL 结尾的命令行参数字符串], [\ ],
    [\ ], [`argv[argc-1] ... argv[0]`，`argv[argc]=NULL`], [`%rsi` 指向 `argv`],
    [\ ], [`libc_start_main` 栈帧 $->$ `main` 的未来栈帧], [`%rdi` 传入 `argc`],
    [栈底（低地址方向）], [\ ], [全局变量 `environ` 指向 `envp`],
  )
  #text(size: 8.8pt, fill: rgb("#7A8699"))[程序启动时：`argc` 在 `%rdi`，`argv` 指针在 `%rsi`，`envp` 指针在 `%rdx`；`environ` 是全局变量指向 `envp`（`getenv/putenv/printenv` 操作环境变量）。]
]

#example("`execve` 在子进程中替换程序（shell 的基础）")[
  #strong[题目]：已知子进程执行下列代码，其中 `myargv = {"/bin/ls", "-lt", "/usr/include", NULL}`，`environ` 为当前环境变量表。说明 `execve` 成功后进程的代码/数据/堆栈、PID、打开文件描述符分别如何变化；为什么它成功时不返回、只有在失败时才执行 `printf("Command not found")` 与 `exit(1)`；`argv` 与 `envp` 在栈上如何布局。

  ```c
  if ((pid = Fork()) == 0) {                    /* 子进程运行新程序 */
      if (execve(myargv[0], myargv, environ) < 0) {
          printf("%s: Command not found.\n", myargv[0]);
          exit(1);
      }
  }
  ```
  若 `myargv = {"/bin/ls", "-lt", "/usr/include", NULL}`，则在子进程中执行 `/bin/ls -lt /usr/include`（`argc==3`），环境变量用当前 `environ`。注意 `execve` 成功后原进程的代码/数据被全部覆盖；只保留 PID 与打开的 fd；失败才执行 `printf/exit`。
]

#method("写 shell 的四件套模板（必背）")[
  + `fork()` 创建子进程；
  + 子进程 `execve(argv[0], argv, environ)`（或 `execvp`），失败 `exit`；
  + 父进程若前台则 `waitpid(pid, &status, 0)`，若后台则打印作业信息后返回；
  + 对后台作业要处理 `SIGCHLD` 异步回收（否则产生僵尸）；对前台作业可用 `waitpid` 或 `sigsuspend` 等待。
]

#example("简单 shell 的 `eval`（shellex.c）与缺陷")[
  #strong[题目]：阅读下列简单 shell 的 `eval` 函数：解析命令行得到 `argv` 与 `bg`，非内置命令在子进程中 `execve`；前台时父进程 `waitpid` 等待，后台时直接打印作业信息。指出前台/后台两条路径的执行过程；为什么后台作业会变成僵尸、`waitpid` 能否放到后台路径；说明如何使用 `SIGCHLD` 处理函数修复。

  ```c
  void eval(char *cmdline) {
      char *argv[MAXARGS]; char buf[MAXLINE];
      int bg = parseline(buf, argv);          /* 解析参数，判断是否 & 后台 */
      if (argv[0] == NULL) return;
      if (!builtin_command(argv)) {
          pid_t pid;
          if ((pid = Fork()) == 0) {          /* 子进程 */
              if (execve(argv[0], argv, environ) < 0) {
                  printf("%s: Command not found.\n", argv[0]); exit(0);
              }
          }
          if (!bg) {                          /* 前台：同步等待 */
              int status;
              if (waitpid(pid, &status, 0) < 0) unix_error("waitfg: waitpid error");
          } else printf("%d %s", pid, cmdline); /* 后台：不等待 */
      }
  }
  ```
  问题：后台作业结束时#hl[没人 wait]，变成僵尸，长期运行会耗尽内核内存。解决：内核在子进程结束时给父进程发 `SIGCHLD` 信号，shell 注册处理函数异步回收——这就是信号机制。
]

#note("系统调用错误处理规矩")[
  Linux 系统级函数出错通常返回 $-1$ 并设置全局 `errno`（`strerror(errno)` 转成错误消息）。#key[硬性规定：检查每个系统级函数的返回状态]，唯一例外是返回 `void` 的函数。CS:APP 的 Stevens 风格包装函数（`Fork`、`Waitpid`、`Open`……）在失败时调用 `unix_error` 打印错误并退出，简化正文代码。
]

== 8.3 信号

=== 信号的概念与分类

#defn("信号（Signal）")[
  信号是一条#hl[小消息]，通知进程系统中发生了某种类型的事件。类似异常和中断，但发生在#hl[进程层面]：由内核（有时是内核应另一个进程的请求）发送给某个进程。信号类型用小整数 ID（1–30）标识；信号里#key[唯一的信息就是 ID 和“它到了”]。\
  发送（send）：内核通过更新目标进程上下文中的状态来投递信号——内核检测到系统事件（除零 `SIGFPE`、子进程终止 `SIGCHLD` 等），或另一进程调用 `kill` 系统调用请求内核发送。\
  接收（receive）：目标进程被内核强迫以某种方式响应：忽略；终止（可带 core dump）；或#hl[捕获]——执行用户级处理函数 `handler(sig)`。处理函数返回后回到原控制流被中断的下一条指令。
]

#table(
  columns: (0.5fr, 0.85fr, 0.95fr, 2.0fr),
  align: (center, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([ID], [名称], [默认动作], [对应事件]),
  [2], [`SIGINT`], [终止], [用户按 Ctrl-C（键盘前台进程组）],
  [9], [`SIGKILL`], [终止], [杀死程序；#key[不能被捕获或忽略]],
  [11], [`SIGSEGV`], [终止], [段错误（非法内存引用）],
  [13], [`SIGPIPE`], [终止], [向已关闭的管道/套接字写数据],
  [14], [`SIGALRM`], [终止], [定时器信号（`alarm`）],
  [17], [`SIGCHLD`], [忽略], [子进程停止或终止],
  [19], [`SIGSTOP`], [停止], [停止进程（不可捕获/忽略）],
  [20], [`SIGTSTP`], [停止], [用户按 Ctrl-Z],
)

#defn("未决（Pending）与阻塞（Blocked）")[
  信号#strong[已发送但尚未被接收]称为#strong[未决]。任何时候每种类型#hl[至多一个未决信号]——#key[信号不排队]：若进程已有类型 $k$ 的未决信号，之后再发来的类型 $k$ 信号被#hl[直接丢弃]。\
  进程可以#strong[阻塞]某些信号：被阻塞的信号可以到达（pending 置位），但#hl[直到解除阻塞才会被接收]。内核为每个进程维护两个位向量：`pending`（未决集合：发送时置位，接收时清零）与 `blocked`（阻塞集合，也叫信号掩码 signal mask，由 `sigprocmask` 修改）。
]

#figbox("图 8-4 信号接收的判定")[
  #text(size: 9.2pt)[当内核准备把控制权交回进程 `p`（从异常处理返回）时：计算 `pnb = pending & ~blocked`（未阻塞的未决信号集合）。若 `pnb == 0`，执行 `p` 的下一条指令；否则选 `pnb` 中#hl[最小非零位]的 $k$，强制 `p` 接收信号 $k$（触发默认动作或执行 handler），处理完后继续检查 `pnb` 中剩余位，直到处理完所有非零位，再返回 `p` 的逻辑控制流。]
]

=== 进程组与发送信号

#defn("进程组（Process Group）")[
  每个进程恰好属于一个进程组。`getpgrp()` 返回当前进程组 ID，`setpgid(pid, pgid)` 改变进程组。Shell 为每个作业（job）创建进程组：前台作业一个组，每个后台作业一个组。\
  `/bin/kill`：`/bin/kill -9 24818` 向进程 24818 发 `SIGKILL`；`/bin/kill -9 -24817` 向进程组 24817 的#hl[每个进程]发 `SIGKILL`（负号表示进程组）。\
  键盘：Ctrl-C 使内核向前台进程组的每个进程发 `SIGINT`（默认终止）；Ctrl-Z 发 `SIGTSTP`（默认停止/挂起）。`ps` 的 `STAT`：首字母 `S` 睡眠、`T` 停止、`R` 运行；第二位 `s` 会话首进程、`+` 前台进程组。
]

#example("用 `kill` 函数发送信号（fork12）")[
  #strong[题目]：父进程 `fork` 出 N 个无限循环的子进程，然后循环执行 `kill(pid[i], SIGINT)`，再用 `wait` 回收并检查 `WIFEXITED/WEXITSTATUS/WIFSIGNALED/WTERMSIG`。问各子进程的终止原因是什么、`WIFEXITED` 与 `WIFSIGNALED` 哪个为真、`wait` 返回什么，`kill` 的返回值如何判断。
]

=== 接收信号：默认动作与处理函数

#defn("默认动作与 `signal` 安装")[
  每种信号的默认动作是：终止进程、停止进程直到 `SIGCONT` 重启、或忽略。\
  `handler_t *signal(int signum, handler_t *handler)` 修改信号 `signum` 的默认行为：`SIG_IGN` 忽略；`SIG_DFL` 恢复默认；否则 `handler` 是用户级处理函数地址（“安装”处理函数，执行它叫“捕获/处理”信号）。处理函数执行 `return` 后，控制返回到被信号打断的那条指令处继续执行。
]

#example("信号处理函数示例（sigint.c）")[
  #strong[题目]：下列程序用 `signal(SIGINT, sigint_handler)` 安装处理函数，然后调用 `pause()` 等待信号。问：按 Ctrl-C 时控制流如何转移、处理函数返回后回到哪里、若 `pause` 前信号已到达会怎样；handler 中调用 `printf/sleep/exit` 是否满足异步信号安全，应该改用什么？

  ```c
  void sigint_handler(int sig) {   /* SIGINT 处理函数 */
      printf("So you think you can stop the bomb with ctrl-c, do you?\n");
      sleep(2);
      printf("Well..."); fflush(stdout);
      sleep(1);
      printf("OK. :-)\n");
      exit(0);
  }
  int main() {
      if (signal(SIGINT, sigint_handler) == SIG_ERR)
          unix_error("signal error");
      pause();                     /* 等待信号 */
      return 0;
  }
  ```
  注意：处理函数里调用 `printf`/`exit` 都#key[不是异步信号安全的]（仅作演示）；生产代码用 `write` 或 SIO 包装。
]

#note("信号处理函数是“并发流”")[
  处理函数与主程序#hl[并发]执行（不是新进程，但是独立的逻辑流）；处理函数可被其他不同信号的处理函数#hl[嵌套打断]；但内核#hl[隐式阻塞]当前正在处理的信号类型（同类型信号不会重入）。\
  显式阻塞：`sigprocmask(SIG_BLOCK, &mask, &prev_mask)` 阻塞集合中的信号并保存旧掩码；`SIG_SETMASK` 恢复；`SIG_UNBLOCK` 解除。构造集合：`sigemptyset`、`sigfillset`、`sigaddset`、`sigdelset`。
]

=== 安全地处理信号（G0–G5）

#method("写安全信号处理函数的五条准则")[
  + #strong[G0 尽量简单]：例如只设置一个全局标志然后返回。
  + #strong[G1 只调用异步信号安全函数]：`printf`、`sprintf`、`malloc`、`exit` #key[都不安全]。
  + #strong[G2 保存并恢复 `errno`]：入口 `int olderrno = errno;`，出口 `errno = olderrno;`，否则会覆盖主程序或其他处理函数设置的 `errno`。
  + #strong[G3 保护共享数据结构]：访问共享全局数据时临时阻塞所有信号（`sigfillset` + `sigprocmask`）。
  + #strong[G4 全局变量声明为 `volatile`]：防止编译器把它缓存在寄存器里（主程序或信号处理程序看不到更新）。
  + #strong[G5 全局标志声明为 `volatile sig_atomic_t`]：只做读/写（如 `flag = 1`，不要 `flag++`），这种标志不需要额外保护。
]

#note("异步信号安全函数")[
  函数是异步信号安全的：要么#hl[可重入]（所有变量都在栈帧上），要么不能被信号中断。POSIX 保证约 117 个函数安全，常见的有 `_exit`、`write`、`wait`、`waitpid`、`sleep`、`kill`、`sigprocmask`、`sem_post`；`printf`、`sprintf`、`malloc`、`exit` #key[不安全]。现实很残酷：`write` 是唯一异步信号安全的输出函数。CS:APP 提供可重入的 SIO 包：`sio_puts`、`sio_putl`、`sio_error`，用于在 handler 里安全输出（`sigintsafe.c` 用 `Sio_puts` + `_exit(0)` 重写上面的 handler）。
]

#example("信号不排队：为什么 `ccount` 总是 2（fork14 与作业 8.23）")[
  #strong[题目]：下列 `fork14` 中父进程注册 `SIGCHLD` handler（每次只 `wait` 一个子进程并 `sleep(1)`），父进程 fork 5 个立即退出的子进程后自旋等待 `ccount == 0`。解释为什么实际只回收 2 个孩子、`ccount` 停在 3：结合 `pending/blocked` 位向量与“信号不排队”说明；给出把 handler 改成循环 `waitpid(-1, NULL, WNOHANG)` 的修复。

  ```c
  int ccount = 0;
  void child_handler(int sig) {
      int olderrno = errno;
      pid_t pid;
      if ((pid = wait(NULL)) < 0) Sio_error("wait error");
      ccount--;
      Sio_puts("Handler reaped child "); Sio_putl((long)pid); Sio_puts(" \n");
      sleep(1);              /* 故意慢，制造后续 SIGCHLD 堆积 */
      errno = olderrno;
  }
  void fork14() {
      pid_t pid[N]; int i; ccount = N;
      Signal(SIGCHLD, child_handler);
      for (i = 0; i < N; i++) {
          if ((pid[i] = Fork()) == 0) { Sleep(1); exit(0); }
      }
      while (ccount > 0) ;    /* 自旋等待 */
  }
  ```
  5 个子进程几乎同时退出：第一个 `SIGCHLD` 处理期间，内核隐式阻塞 `SIGCHLD`，其余 4 个信号到达时 `pending` 位已为 1，#key[全部被折叠成一个]；handler 只 `wait` 了一个孩子，第一次返回后又收到一次（剩下的那个 pending），共回收 2 个，进程卡在 `while(ccount>0)`。\
  #strong[修复]：handler 里用循环回收：
  ```c
  void child_handler2(int sig) {
      int olderrno = errno; pid_t pid;
      while ((pid = wait(NULL)) > 0) {
          ccount--;
          Sio_puts("Handler reaped child "); Sio_putl((long)pid); Sio_puts(" \n");
      }
      if (errno != ECHILD) Sio_error("wait error");
      errno = olderrno;
  }
  ```
  #key[不能靠信号计数事件]；收到一个 `SIGCHLD` 后必须循环 `waitpid(-1, NULL, WNOHANG)` 直到返回 0 或 `ECHILD`。
]

#note("可移植的信号处理：`sigaction`")[
  不同 Unix 信号语义有差异：老系统捕获后把动作恢复默认；被中断的慢系统调用可能返回 `EINTR`；有的系统不阻塞正在处理的信号类型。解决：用 `sigaction`。CS:APP 的 `Signal` 包装：
  ```c
  handler_t *Signal(int signum, handler_t *handler) {
      struct sigaction action, old_action;
      action.sa_handler = handler;
      sigemptyset(&action.sa_mask);       /* 处理期间阻塞 sa_mask 中信号（空表示不额外阻塞；当前信号总是隐式阻塞） */
      action.sa_flags = SA_RESTART;       /* 尽量自动重启被中断的系统调用 */
      if (sigaction(signum, &action, &old_action) < 0)
          unix_error("Signal error");
      return old_action.sa_handler;
  }
  ```
]

=== 同步并发流：消除竞争与显式等待信号

#warn("经典竞争：`addjob` 与 SIGCHLD（procmask1.c）")[
  ```c
  Signal(SIGCHLD, handler);
  while (1) {
      if ((pid = Fork()) == 0) Execve("/bin/date", argv, NULL);
      Sigprocmask(SIG_BLOCK, &mask_all, &prev_all);  /* 错！fork 之后再阻塞 */
      addjob(pid);
      Sigprocmask(SIG_SETMASK, &prev_all, NULL);
  }
  ```
  若子进程在父进程 `addjob(pid)` 之前就执行完，内核立刻发送 `SIGCHLD` $->$ 父进程进入 `handler` $->$ `waitpid` 回收子进程并 `deletejob(pid)`——但此时 `pid` 还没加入作业表！随后父进程才 `addjob(pid)`，这个作业永远残留（无法被删除），并且 handler 其实已经回收了进程。这就是#hl[竞争条件]：程序结果依赖两个流的相对执行顺序。\
  #strong[正确做法（procmask2.c）]：
  ```c
  Sigemptyset(&mask_one); Sigaddset(&mask_one, SIGCHLD);
  Sigfillset(&mask_all);
  Signal(SIGCHLD, handler);
  while (1) {
      Sigprocmask(SIG_BLOCK, &mask_one, &prev_one);  /* fork 前阻塞 SIGCHLD */
      if ((pid = Fork()) == 0) {
          Sigprocmask(SIG_SETMASK, &prev_one, NULL); /* 子进程恢复掩码（解除阻塞） */
          Execve("/bin/date", argv, NULL);
      }
      Sigprocmask(SIG_BLOCK, &mask_all, NULL);       /* 父进程屏蔽所有信号 */
      addjob(pid);
      Sigprocmask(SIG_SETMASK, &prev_one, NULL);     /* 解除，此时 SIGCHLD 可被接收 */
  }
  ```
  关键：在 `fork` 前阻塞 `SIGCHLD`，保证 `fork` 到 `addjob` 之间信号不会打断；子进程在 `execve` 前恢复原掩码，避免新程序继承阻塞。handler 内用 `while ((pid = waitpid(-1, NULL, 0)) > 0)` 回收并保护 `deletejob`（屏蔽所有信号）。
]

#method("显式等待信号：`pause` 的竞争与 `sigsuspend` 的原子性")[
  需求：等待 `SIGCHLD` 到来（如 shell 等前台作业）。朴素写法：
  ```c
  while (!pid) pause();   /* 错：检查 !pid 后、调用 pause 前若信号到达，pause 会永远沉睡 */
  ```
  `pause()` 挂起直到收到任意信号；但它与 `while(!pid)` 的检查之间有#hl[竞争窗口]。`sleep(1)` 版本正确但太慢。\
  解决：`sigsuspend(&mask)` = 原子地（不可被打断地）执行“设置信号掩码为 `mask`，挂起进程直到收到信号，然后恢复原掩码”。配合“先阻塞 `SIGCHLD`，在 `sigsuspend` 中临时解除”：
  ```c
  Sigprocmask(SIG_BLOCK, &mask, &prev);       /* 阻塞 SIGCHLD */
  if (Fork() == 0) exit(0);
  pid = 0;
  while (!pid) Sigsuspend(&prev);             /* 原子地解除阻塞并睡眠，收到信号返回时恢复阻塞 */
  Sigprocmask(SIG_SETMASK, &prev, NULL);      /* 可选：彻底解除 */
  ```
  这样信号只可能在“解除阻塞并挂起”这个原子操作之后到达，不会丢；`volatile sig_atomic_t pid;` 由 `sigchld_handler` 设为 `waitpid` 返回值，`sigint_handler` 为空函数用于吞掉 Ctrl-C 防止进程被终止。
]

=== 非本地跳转：`setjmp` / `longjmp`

#defn("`setjmp` 与 `longjmp`")[
  用户级机制，把控制流转移到任意位置，能打破“调用/返回”纪律；用于错误恢复和信号处理。
  + `int setjmp(jmp_buf j)`：必须在 `longjmp` 之前调用；记住当前环境（寄存器上下文、栈指针、PC 值存入 `j`），标识一个返回点；#strong[调用一次，返回一次或多次]——第一次返回 0，之后每次从 `longjmp` 跳回都“再次返回”`longjmp` 传入的值。
  + `void longjmp(jmp_buf j, int i)`：#strong[调用一次，永不返回]——恢复 `j` 中的寄存器上下文（栈指针、基址指针、PC），把返回值寄存器 `%eax` 设为 `i`，跳回 `setjmp` 处（`setjmp` 这次返回 `i`）。
]

#example("跨多层函数直接返回调用方（setjmp/longjmp）")[
  #strong[题目]：已知 `foo()` 中 `if (error1) longjmp(buf, 1); bar();`，`bar()` 中 `if (error2) longjmp(buf, 2);`；`main` 中在 `switch (setjmp(buf))` 里分别处理返回值 0/1/2。设 `error1=0, error2=1`，问程序打印哪条信息；说明 `setjmp` 首次与后续返回值、`longjmp` 如何丢弃中间栈帧；若 `bar` 已返回后再 `longjmp` 到 `bar` 的保存点会怎样。

  ```c
  jmp_buf buf;
  void foo(void) { if (error1) longjmp(buf, 1); bar(); }
  void bar(void) { if (error2) longjmp(buf, 2); }
  int main() {
      switch (setjmp(buf)) {
      case 0:  foo(); break;
      case 1:  printf("Detected an error1 condition in foo\n"); break;
      case 2:  printf("Detected an error2 condition in bar\n"); break;
      default: printf("Unknown error condition in foo\n");
      }
      exit(0);
  }
  ```
  `bar` 中出错可直接跳回 `main` 的 `setjmp` 返回点，中间栈帧全部被丢弃。
]

#warn("`longjmp` 的栈约束")[
  `longjmp` 只能跳回#hl[尚未返回的活跃函数]中的 `setjmp` 环境（遵循栈纪律）。不能跳到一个已经执行完并返回的函数里——那个栈帧已被销毁；`P2` 已经 `return` 后再 `longjmp(env,1)` 是未定义行为（栈上数据可能被覆盖）。例：`P1` 调 `P2`，`P2` `setjmp` 后返回，`P1` 再调 `P3`，`P3` `longjmp` 到 `P2` 的环境 —— 栈帧已不存在，错误；而 `P1` 的 `setjmp` 尚在活跃栈中则合法（逐层退栈）。
]

#example("综合：Ctrl-C 后自动重启的程序（restart.c）")[
  #strong[题目]：下列 `restart.c` 用 `sigsetjmp(buf, 1)` 保存返回点，`SIGINT` handler 调用 `siglongjmp(buf, 1)`，主循环每秒用 `Sio_puts` 打印 `processing...`。描述程序第一次启动以及每次按 Ctrl-C 后的完整输出序列；说明 `sigsetjmp` 第二参数 1 的作用，以及为什么这里要用 `sigsetjmp/siglongjmp` 而不是普通 `setjmp/longjmp`。

  ```c
  sigjmp_buf buf;
  void handler(int sig) { siglongjmp(buf, 1); }
  int main() {
      if (!sigsetjmp(buf, 1)) {
          Signal(SIGINT, handler);
          Sio_puts("starting\n");
      } else
          Sio_puts("restarting\n");
      while (1) {
          Sleep(1);
          Sio_puts("processing...\n");
      }
      exit(0);
  }
  ```
  `sigsetjmp(buf, 1)` 第二个参数为 1 表示保存信号掩码，`siglongjmp` 恢复掩码（普通 `setjmp/longjmp` 不保存/恢复信号掩码）。按 Ctrl-C $->$ handler `siglongjmp` 回到 `sigsetjmp` 处并返回 1 $->$ 打印 `restarting` 继续循环。
]

#method("信号类题目的固定分析顺序")[
  + 谁发信号？发给哪个#hl[进程/进程组]？信号类型是什么？默认动作还是被捕获？
  + 检查 `pending & ~blocked`：信号到达时它是否被阻塞？是否已有同类型未决（#key[信号不排队]）？
  + 处理函数里做了什么？是否只调用异步信号安全函数？是否保存 `errno`？是否循环 `waitpid`？
  + 是否存在竞争：`fork` 与 `addjob` 之间、`while(!flag)` 与 `pause` 之间？用 `sigprocmask` 或 `sigsuspend` 原子化。
  + 父子/线程共享什么：文件偏移、全局变量、作业表？
]

== 8.4 典型例题与易错点

#example("例题 1：fork 输出计数（作业 8.11 / 8.12 / 8.14 / 8.15 / 8.19）")[
  #strong[题目]：判断下列 5 段程序各自输出多少行 `hello` 并说明理由：① `for (i=0;i<2;i++) Fork(); printf("hello\n");`；② `doit(){ Fork(); Fork(); printf("hello\n"); } main(){ doit(); printf("hello\n"); }`；③ `doit(){ if (Fork()==0) { Fork(); printf("hello\n"); exit(0); } } main(){ doit(); printf("hello\n"); }`；④ 同③但子分支把 `exit(0)` 换成 `return;`；⑤ `foo(n){ for (i=0;i<n;i++) Fork(); printf("hello\n"); }`（$n>=1$）。

  #table(
    columns: (2.1fr, 2.6fr),
    align: (left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([程序结构], [hello 行数 / 解释]),
    [`for(i=0;i<2;i++) Fork(); printf("hello\n");`], [$2^2=4$ 行：每轮所有进程都 fork，进程数翻倍],
    [`doit(){ Fork(); Fork(); printf("hello\n"); } main(){ doit(); printf("hello\n"); }`], [$4+4=8$ 行：`doit` 里 4 个进程各打印一次，返回 `main` 后 4 个进程又各打印一次],
    [`doit(){ if(Fork()==0){ Fork(); printf("hello\n"); exit(0);} } main(){ doit(); printf("hello\n"); }`], [子进程分支里第二次 fork 出 2 个进程打印后 `exit`；父进程不进入 if，返回 main 打印 1 行 $->$ 共 $2+1=3$ 行],
    [`doit(){ if(Fork()==0){ Fork(); printf("hello\n"); return;} return; } main(){ doit(); printf("hello\n"); }`], [子分支内 2 个进程打印 1 次后返回 main，父进程也返回 main，共 3 个进程在 main 各打印 $->$ $2+3=5$ 行],
    [`foo(n){ for(i=0;i<n;i++) Fork(); printf("hello\n"); }`], [$2^n$ 行],
  )
]

#example("例题 2：父进程 waitpid 与退出状态（作业 8.4 / 8.17 与 8.21）")[
  #strong[题目]：给出下列 8.17 程序的所有可能输出，并说明各行的偏序关系。另说明 8.21 中：`fork` 后子进程打印 `a` 后 `exit(0)`，父进程打印 `b` 后 `waitpid` 再打印 `c`，所有可能输出是什么。
  偏序：`Hello` 最先；子进程打印 `1` 后 `Bye`，以状态 2 退出；父进程打印 `0`，然后 `waitpid` 阻塞直到子进程退出（`Bye` 之后）才打印 `2`，再打印 `Bye`。`0` 可插在子进程 `1` 之前、`1` 与 `Bye` 之间、或 `Bye` 之后（`2` 之前）——共 3 种输出。\
  8.21：子进程打印 `a` 后 `exit`；父进程打印 `b` 后 `waitpid`，再 `printf("c")`。`c` 必在 `a` 和 `b` 之后，`a/b` 顺序任意 $->$ `abc` 或 `bac`。
]

#example("例题 3：atexit 与 fork 继承（作业 8.18）")[
  #strong[题目]：下列程序第一次 `Fork` 后子进程调用 `atexit(end)`（`end` 打印 `2`），随后父子各自再 `Fork` 并分别打印 `0` 或 `1` 后 `exit(0)`。问共有几个进程、每个进程的完整输出序列是什么、所有合法交错需满足哪些偏序约束，并判断选项 A–E 中哪些输出可能。
  第一次 fork 的子进程 P1 注册了 `end`，父进程 P0 没注册。第二次 fork：P0 产生 P0c（打印 `0`）；P0 打印 `1`；P1 产生 P1c（继承 atexit 表）——P1 打印 `1` 后 `exit` 触发 `end` 打印 `2`，P1c 打印 `0` 后 `exit` 触发 `2`。四个控制流输出集合：`1`、`0`、`12`、`02`，任意合法交错；所以总长 6、两个 0 两个 1 两个 2，且每个 `2` 必须跟在所属进程的 `0` 或 `1` 之后。答案 A、C、E 可能，B、D 不可能（如开头出现 2，或第二个 2 前没有 0 与之配对）。
]

#example("例题 4：sigprocmask 消除竞争与超时机制（实验 msh）")[
  #strong[题目]：实验 msh 中：① `fork` 前用 `sigprocmask` 只阻塞 `SIGCHLD`，子进程 `setpgid(0,0)` 后恢复掩码再 `execvp`，父进程阻塞所有信号后 `addjob` 再恢复；② 内置 `timeout <sec> <cmd>` 用 `sigsetjmp(timeout_buf,1)` 设返回点，`alarm(sec)` 后等待，超时由 `SIGALRM` handler 执行 `write`、`kill(-child,SIGKILL)`、`siglongjmp`。分别说明这两段如何消除竞争并实现超时恢复，handler 中哪些函数安全/不安全。
  内置命令 `timeout <sec> <cmd>`：`sigsetjmp(timeout_buf, 1)` 设返回点 $->$ `fork` 子进程 $->$ 父进程 `alarm(sec)` $->$ 若超时，`SIGALRM` handler 用异步信号安全的 `write` 打印 `Timeout!`、`kill(-timeout_child_pid, SIGKILL)`、`siglongjmp(timeout_buf, 1)`；`sigsetjmp` 返回非 0 时 `alarm(0)`、清理作业表、返回 shell 提示符。注意：handler 里不能 `printf`/`malloc`；`sigsetjmp` 第二个参数为 1 会恢复被中断的信号掩码。
]

#example("例题 5：`execve` 实现 `myls` 与 `mysystem`（作业 8.20 / 8.22）")[
  #strong[题目]：编写 `myls`（行为同 `/bin/ls`，接受相同命令行参数与环境变量）与 `int mysystem(char *command)`（通过 `/bin/sh -c command` 执行；正常退出返回命令退出码，异常终止返回 shell 状态）。说明两者如何调用 `fork/execve/waitpid`、参数与环境如何传递，以及如何用 `WIFEXITED/WEXITSTATUS/WIFSIGNALED/WTERMSIG` 得到返回值。
  `mysystem(char *command)`：`fork` 后在子进程构造 `argv = {"sh", "-c", command, NULL}` 并 `execve("/bin/sh", argv, environ)`（失败 `exit(127)`）；父进程 `waitpid(pid,&status,0)`；若 `WIFEXITED(status)` 返回 `WEXITSTATUS(status)`，若 `WIFSIGNALED(status)` 返回 `WTERMSIG(status)`。
]

#warn("第 8 章高频易错点")[
  + #key[`fork` 之后父子地址空间独立，但打开文件共享]：全局变量/局部变量互不影响；但如果 `fork` 前打开文件，父子共享文件偏移，读操作会互相推进文件位置。
  + #key[`fork` 后用 `exit` 还是 `return` 决定子进程是否继续执行 `main`]：`exit(0)` 立刻终止整个进程；`return` 返回上层（如 `main`）继续执行，会导致额外的 `printf`（8.14 vs 8.15：3 行 vs 5 行）。
  + `wait` 只回收#key[子进程]（不是任意进程）；`waitpid` 的 `WNOHANG` 不阻塞，返回 0 表示“有子进程但都没结束”；`WIFSIGNALED` 为真时用 `WTERMSIG`（不是 `WEXITSTATUS`）。
  + #key[僵尸进程]是“子进程已终止但父进程未回收”；#key[孤儿进程]是“父进程先终止，子进程被 init 收养”。两者别反。
  + 信号#key[不排队]：同一类型只有一个 pending 位；处理函数执行期间同类型信号隐式阻塞；计数事件要用循环 `waitpid` 或不用信号。
  + handler 中不能调用 `printf`、`malloc`、`exit`（改为 `write`/`_exit` 或 SIO）；入口保存 `errno`，出口恢复；共享标志加 `volatile` / `volatile sig_atomic_t`。
  + `while (!flag)` + `pause()` 存在检查—挂起之间竞争，必须用 `sigsuspend`（原子解除阻塞并睡眠）；`fork` 前要阻塞 `SIGCHLD` 避免 `addjob` 竞争。
  + `setjmp` 第一次返回 0，`longjmp(buf, i)` 让它返回 `i`；`longjmp` 只能跳回尚未返回的栈帧（栈纪律）；`sigsetjmp/siglongjmp` 还会恢复信号掩码。
  + `execve` 不创建新进程（PID、打开的 fd、信号上下文不变），只替换程序映像；`execve` 成功永不返回，只有出错返回 $-1$。
  + 缺页是#hl[故障（fault）]且通常#hl[可恢复]（重新执行指令）；段错误是缺页处理程序判定地址非法后向进程发送 `SIGSEGV`；系统调用是#hl[陷阱（trap）]，返回下一条指令。
]

#extend("ECF 与真实系统")[
  + #strong[终端与作业控制]：shell 通过进程组和 `tcsetpgrp` 实现前后台切换；Ctrl-C/Ctrl-Z 由终端驱动向整个前台进程组广播；`fg/bg` 用 `SIGCONT`。
  + #strong[服务端编程]：Web 服务器（第 11 章）、shell、数据库都要处理 `SIGCHLD` 回收子进程与 `SIGPIPE`（忽略或处理），否则会积累僵尸或被杀。
  + #strong[语言运行时]：C++ 异常、Java 异常、Python `try/finally` 在运行时层面都类似非本地跳转（会展开栈）；`longjmp` 不展开栈、不跑析构，容易泄漏资源，C 代码中更常用 `goto` 统一错误出口。
  + #strong[与第 12 章]：线程与信号交互更复杂（信号可发给进程或特定线程）；`pthread_sigmask`、`sigwait` 是异步安全的线程化信号处理方式。
]



== 易混对比与条件失效（速查卡）

#table(
  columns: (1.05fr, 1.75fr, 1.7fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([易混点], [正确区分], [条件失效会怎样]),
  [fork / execve / waitpid], [fork 复制出子进程（返回两次）；execve 替换当前进程映像（不返回）；waitpid 回收子进程（返回 PID/状态）], [把 execve 当 fork 用 $->$ 父进程被替换；不 wait $->$ 僵尸；`waitpid` 等错 pid $->$ 阻塞],
  [fork 后 `exit` vs `return`], [`exit` 终止当前进程；`return` 返回上层继续执行], [子分支该 exit 却 return，会回到 main 多打印（3 行变 5 行）],
  [中断/陷阱/故障/终止], [中断/陷阱返 `I_next`；故障重执行 `I_current`；终止不返回], [把缺页当终止 $->$ 以为每次访问都杀进程；系统调用返回点写错],
  [signal vs sigaction], [sigaction 可设 `sa_mask`/`SA_RESTART`，语义可移植], [老 `signal` 下被中断的 `accept/read` 返回 `EINTR` 未处理 $->$ 服务异常],
  [pause vs sigsuspend], [sigsuspend 原子解除阻塞+睡眠；pause 有检查-挂起窗口], [`while(!flag) pause()` 丢信号后永久睡眠],
  [阻塞 vs 忽略], [忽略是接收后不处理；阻塞是根本不接收（保持 pending）], [混为一谈会以为信号丢失或处理顺序错],
)

#chsend(
  [异常四类：中断/陷阱返回下一条，故障重执行，终止不返回；系统调用号在 `%rax`、返回在 `%rax`（$-4095..-1$ 错误）。进程 = 逻辑流+私有地址空间；fork 一次两次返回；进程图取拓扑序；`exit` 终止、`return` 返回；waitpid 宏 `WIFEXITED/WEXITSTATUS`、`WIFSIGNALED/WTERMSIG`；execve 覆盖映像但不返回。信号：pending/blocked 位向量、不排队；接收算 `pending & ~blocked` 取最小位；handler G0–G5；`procmask` 消除 fork/addjob 竞争；`sigsuspend` 原子等待；`setjmp` 首次 0 / `longjmp` 使其返回 i，仅活跃栈帧。],
  [fork 输出 8.2｜信号 trace 8.3｜wait/execve 8.2｜竞争修复 8.3｜完整题见《作业精讲》第 8 章],
  [① `fork` 子进程返回什么？② 僵尸与孤儿如何产生、谁回收？③ `while(!flag) pause()` 的竞争是什么？怎么改？④ 为什么 5 个 `SIGCHLD` 最后只计数 2？⑤ `setjmp/longjmp` 各返回几次、能跳回已返回函数吗？],
  [① 0 ② 子终止父未 wait=僵尸，父先终止=孤儿（init 收养回收）③ 检查后到 pause 前信号到达会永久睡；先阻塞信号、循环 `sigsuspend` ④ 同类型只占一个 pending 位且不排队 ⑤ setjmp 一次调用多次返回（0/i），longjmp 一次不返回；只能跳活跃栈帧，不能跳已返回函数],
)
