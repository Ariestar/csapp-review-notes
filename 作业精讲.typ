// 作业精讲 —— 独立习题册（与主笔记配套）
#set document(title: "计算机系统导论（下）作业精讲（CSAPP 第 7–12 章）", author: "wolllf (https://github.com/Ariestar)")
#set page(paper: "a4", margin: (x: 2.0cm, y: 2.2cm), numbering: "1",
  header: context {
    set text(size: 8pt, fill: rgb("#7A8699"))
    grid(columns: (1fr, auto), align: (left, right),
      [计算机系统导论（下）· 作业精讲（CSAPP 第 7–12 章）], [武汉大学 · 2026 秋])
    v(-0.35em); line(length: 100%, stroke: 0.4pt + rgb("#C9D3E0"))
  },
  footer: context { set text(size: 8.5pt, fill: rgb("#7A8699")); align(center)[#counter(page).display()] },
)
#set text(font: ("Times New Roman", "SimSun"), size: 10.1pt, lang: "zh", region: "cn")
#set par(justify: true, leading: 0.72em, spacing: 0.92em, first-line-indent: (amount: 2em, all: false))
#set heading(numbering: none)
#show heading.where(level: 1): it => block(above: 1.2em, below: 0.7em)[
  #line(length: 100%, stroke: 1.2pt + navy); #v(0.3em)
  #text(size: 17pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[#it.body]
]
#show heading.where(level: 2): set text(size: 12.2pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))
#show heading.where(level: 3): set text(size: 10.6pt, weight: "bold", fill: blue, font: ("Microsoft YaHei", "SimHei"))
#show raw: set text(font: ("Consolas", "Cascadia Mono", "SimSun"), size: 8.1pt)
#show raw.where(block: true): it => block(width: 100%, breakable: true, above: 0.4em, below: 0.4em,
  fill: rgb("#F7F9FC"), stroke: (left: 2.2pt + blue), inset: (x: 0.65em, y: 0.38em), radius: (right: 2pt), [#it])
#set table(stroke: 0.4pt + rgb("#C9D3E0"), inset: 3.2pt)

#import "template.typ": *

#align(center)[
  #v(0.5cm)
  #text(size: 21pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[计算机系统导论（下）作业精讲]
  #v(0.45em)
  #text(size: 10.5pt, fill: blue)[CSAPP 第 7–12 章 · 与《复习笔记》《模拟考题与详解》配套]
  #v(0.3em)
  #text(size: 9pt, fill: rgb("#7A8699"))[wolllf · https://github.com/Ariestar]
]

#let hw(title, body) = block(
  width: 100%, breakable: true, above: 0.55em, below: 0.55em,
  stroke: (left: 2.5pt + blue), fill: rgb("#F7FAFD"),
  inset: (x: 0.75em, y: 0.5em), radius: (right: 2pt),
)[#text(weight: "bold", fill: navy)[#title]#h(0.5em)#body]

= 作业题精讲（第 7–12 章）

#block(fill: rgb("#F3F6FA"), stroke: (left: 3pt + navy), inset: 0.9em, radius: (right: 3pt), breakable: true)[
  #set par(first-line-indent: 0em)
  本章逐题给出 `hwk/` 六章作业的思路与答案（含课件与教材习题），并附简短的“为什么”。实验报告的关键实现与现象已在各章正文出现，这里只补充最容易被考到的代码片段与结论。
]

== 第 7 章 链接作业（7.6–7.13）

#hw("7.6 填写 swap.o 的符号表条目")[
  #table(
    columns: (0.7fr, 0.9fr, 0.85fr, 0.85fr, 0.8fr),
    align: center,
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([符号], [`.symtab` 条目？], [符号类型], [定义模块], [所在节]),
    [`buf`], [是], [外部 External], [m.o], [`.data`],
    [`bufp0`], [是], [全局 Global], [swap.o], [`.data`],
    [`bufp1`], [是], [局部 Local], [swap.o], [`.bss`],
    [`swap`], [是], [全局 Global], [swap.o], [`.text`],
    [`temp`], [否], [—], [—], [自动变量在栈上],
    [`incr`], [是], [局部 Local], [swap.o], [`.text`],
    [`count`], [是], [局部 Local], [swap.o], [`.data`],
  )
  #strong[理由]：`buf` 只声明 `extern` 未定义因此是外部符号，引用另一模块 `m.o` 中 `.data` 的数组定义；`bufp0` 已初始化指针（强/全局）；`bufp1` 和 `incr` 带 `static` 所以是局部符号，`bufp1` 未初始化进 `.bss`、`incr` 是函数进 `.text`；`swap` 非 static 函数（全局）；`temp` 是普通局部自动变量，编译器用栈管理，不产生符号表条目；`count` 是函数内 `static` 变量，局部符号、显式初始化进 `.data`（实际编译器对 0 值常放 `.bss`，按教材答 `.data`）。
]

#hw("7.7 修改 bar5.c 使 foo5.c 输出正确值")[
  原程序：`foo5.c` 定义 `int x = 15213; int y = 15212;`；`bar5.c` 定义 `double x; void f(){ x = -0.0; }`。链接时 `foo5.c` 的 `int x` 是强符号（已初始化），`bar5.c` 的 `double x` 是弱符号（未初始化），按规则 2 选强符号 `int x`；但 `f()` 按 `double` 向 `x` 的地址写 8 字节，覆盖了相邻的 `y`（`-0.0` 为 `0x8000000000000000`，小端写后 `x` 变 0、`y` 变 `0x80000000`），所以打印 `x = 0x0 y = 0x80000000`。\
  #strong[修改]：把 `bar5.c` 的 `double x;` 改为 `static double x;`（局部符号，不再与 `foo5.c` 的全局 `x` 合并），`f()` 只改自己的静态变量，`foo5.c` 输出 `x = 0x3b6d y = 0x3b6c`（15213 = 0x3b6d，15212 = 0x3b6c）。
]

#hw("7.8 多重定义引用解析（REF/DEF）")[
  A：模块 1 `int main(){}`（强全局），模块 2 `static int main=1; int p2(){}`（`static` 局部符号，链接器看不见冲突）。(a) `REF(main.1) -> DEF(main.1)`（模块 1 的全局 main）；(b) `REF(main.2) -> DEF(main.2)`（模块 2 的局部 main），#hl[无链接错误]。\
  B：模块 1 `int x;`、模块 2 `double x;`，两个都是#hl[弱符号]（未初始化全局变量）$->$ 按规则 3 任选一个 $->$ (a)(b) 都写 `DEF(UNKNOWN)`（链接器任选，可能导致类型/大小不一致的隐患）。\
  C：模块 1 `int x=1;`、模块 2 `double x=1.0;`，两个都是#hl[强符号] $->$ 按规则 1 报错 $->$ (a)(b) 都写 `ERROR`（multiple definition）。
]

#hw("7.9 为什么 bar6 打印 0x48")[
  `bar6.c` 定义 `char main;`（未初始化的#hl[全局弱符号]）；`foo6.c` 定义 `int main(){ p2(); return 0; }`（强符号，函数 main）。链接器按规则 2 选择强符号 `main`（函数），`p2` 中的 `main` 引用被解析到函数 `main` 的入口地址。`printf("0x%x\n", main)` 读取该地址处的第一个字节（`main` 函数第一条指令的首字节）。x86-64 上 `main` 的入口机器码以 `48 83 ec 08`（`sub 0x8,%rsp` 的 REX 前缀）开头，所以读到 `0x48` 并打印 `0x48`。这展示了弱符号引用可以“解析到完全不同类型的强定义”而不报警告的危险。
]

#hw("7.10 静态库链接命令（最少参数）")[
  A. `p.o -> libx.a -> p.o`：`gcc p.o libx.a`。扫描 p.o 记录未解析引用；扫描 libx.a 提取定义它的成员，该成员对 p.o 的引用由已扫描的 p.o 定义解析（已定义符号集合里有）。\
  B. `p.o -> libx.a -> liby.a` 且 `liby.a -> libx.a`：`gcc p.o libx.a liby.a libx.a`。liby.a 成员引用 libx.a 的符号，需要在 liby.a 之后再次扫描 libx.a。\
  C. `p.o -> libx.a -> liby.a -> libz.a` 且 `liby.a -> libx.a -> libz.a`：`gcc p.o libx.a liby.a libx.a libz.a`（先 x、y、再 x 解析 y 对 x 的引用、最后 z）。
]

#hw("7.11 数据段 0x230 与来自文件 0x228 的差异")[
  可执行文件的段头表中，数据段的#hl[内存大小 memsz] = 0x230，而其中来自文件节的部分#hl[文件大小 filesz] = 0x228，相差 8 字节。原因是数据段在内存中还包含 `.bss`（未初始化的全局/静态变量）：`.bss` 在 ELF 中类型为 `NOBITS`，不占文件空间，但加载时必须为其分配内存并清零。0x230 $-$ 0x228 = 8 字节正是 `.bss`（或对齐到 8 字节的 `.bss` 尾部）所占的零初始化空间。
]

#hw("7.12 计算 callq 的 PC 相对重定位值")[
  重定位条目：`r.offset=0xa`，`r.symbol=swap`，`r.type=R_X86_64_PC32`，`r.addend=-4`。`callq` 指令长 5 字节（操作码 `e8` 在偏移 9，4 字节相对偏移在偏移 `0xa`）。公式 `*refptr = ADDR(swap) + addend - (ADDR(.text) + r.offset)`。\
  A. `ADDR(.text)=0x4004e0`，`ADDR(swap)=0x4004f8`：`refaddr = 0x4004e0 + 0xa = 0x4004ea`；值 `0x4004f8 - 4 - 0x4004ea = 0x0a`。验证：下一条指令地址 `0x4004e0 + 0xe = 0x4004ee`；`0x4004ee + 0xa = 0x4004f8`。\
  B. `ADDR(.text)=0x4004d0`，`ADDR(swap)=0x400500`：`refaddr = 0x4004d0 + 0xa = 0x4004da`；值 `0x400500 - 4 - 0x4004da = 0x22`。验证：`0x4004de + 0x22 = 0x400500`。
]

#hw("7.13 工具练习（开放题）")[
  A. `ar -t /usr/lib/x86_64-linux-gnu/libc.a | wc -l` 统计成员 `.o` 数（不同版本不同，教材环境 libc.a 约 1496 个、libm.a 约 444 个）。\
  B. `gcc -Og` 与 `gcc -Og -g` 生成的#hl[代码相同]：`-g` 只在 ELF 中增加 `.debug_*` 调试节（以及可能影响符号表），不改变 `.text` 指令；可用 `objdump -d` 对比或 `size` 比较代码段大小。\
  C. `gcc -v`（或 `gcc -print-file-name=libc.so`、`ldd` 一个编译出的程序）查看驱动使用的共享库：典型为 `libc.so.6`、动态链接器 `ld-linux-x86-64.so.2`，以及编译器辅助库 `libgcc_s.so.1`。
]

== 第 8 章 异常控制流作业（8.9–8.23）

#hw("8.9 进程并发性判断")[
  区间重叠判据：两进程区间 $[s_1,e_1]$、$[s_2,e_2]$ 并发当且仅当 $max(s_1,s_2) < min(e_1,e_2)$。进程时间：A=[5,7]，B=[2,4]，C=[3,6]，D=[1,8]。逐对：AB 不重叠（4 < 5）$->$ #hl[不并发]；AC、AD、BC、BD、CD 均重叠 $->$ #hl[并发]。答案：仅 AB 否，其余皆为是。
]

#hw("8.10 函数行为匹配")[
  `fork` $->$ A（调用一次，返回两次：父得子 PID、子得 0）；`longjmp` $->$ B（调用一次，从不返回，跳回 `setjmp` 保存点）；`execve` $->$ B（成功加载新程序后控制转到新程序入口，永不返回；只有失败返回 $-1$）；`setjmp` $->$ C（调用一次，返回一次或多次：首次返回 0，每次 `longjmp` 跳回再次返回）。
]

#hw("8.11 循环两次 Fork 的输出")[
  `for (i=0;i<2;i++) Fork(); printf("hello\n");`：初始 1 个进程；$i=0$ 后变 2 个；$i=1$ 时 2 个进程各 fork 一次变 $2 times 2=4$ 个；4 个进程各自执行一次 `printf` $->$ 输出 #hl[4 行 hello]。
]

#hw("8.12 doit 内两次 Fork + main 打印")[
  `doit()` 中两次 `Fork()`：1 $->$ 2 $->$ 4 个进程；4 个进程各在 `doit` 内打印 1 行 hello；随后 4 个都 `return` 回到 `main`，各再打印 1 行 $->$ 共 $4+4=8$ 行。
]

#hw("8.13 父子进程变量变化")[
  `int x=3; if(Fork()!=0) printf("x=%d\n",++x); printf("x=%d\n",--x); exit(0);`。父进程：`Fork()` 返回非 0，`++x` 后 $x=4$ 打印 `x=4`，随后 `--x` 后 $x=3$ 打印 `x=3`（父进程内部顺序固定 4 在 3 前）。子进程：`Fork()` 返回 0，跳过 if，`--x` 后 $x=2$ 打印 `x=2`。父子的地址空间独立，互不影响。可行的输出顺序（拓扑序）：`x=4, x=3, x=2`；`x=4, x=2, x=3`；`x=2, x=4, x=3`（共 3 种）。
]

#hw("8.14 条件分支 + exit 的 hello 行数")[
  `doit(){ if(Fork()==0){ Fork(); printf("hello\n"); exit(0); } return; }`。父进程第一次 fork 后跳过 if 返回 `main`，打印 1 行；子进程进入 if 再 fork 出 2 个进程（子进程 + 孙进程），两者各打印 1 行后 `exit(0)` 终止，不回到 `main`。共 $1+2=3$ 行。
]

#hw("8.15 条件分支 + return 的 hello 行数")[
  同上但子分支用 `return` 而非 `exit`：进入 if 的子进程 fork 出 2 个进程，各打印 1 行后 `return` 回 `main`；父进程也 `return` 回 `main`。共 3 个进程回到 `main` 各打印 1 行。总 $2+3=5$ 行。
]

#hw("8.16 父子独立地址空间与 counter")[
  `int counter=1; if(fork()==0){ counter--; exit(0);} else { Wait(NULL); printf("counter = %d\n", ++counter); }`。`fork` 后子进程得到父进程地址空间的独立副本，子进程 `counter--` 只改自己的副本（变 0）然后退出；父进程 `Wait` 回收子进程后自己的 `counter` 仍为 1，`++counter` 得 2。输出 `counter = 2`。
]

#hw("8.17 进程图与所有可能输出")[
  程序：`printf("Hello\n"); pid=Fork(); printf("%d\n", !pid); if(pid!=0){ if(waitpid(-1,&status,0)>0) if(WIFEXITED(status)) printf("%d\n", WEXITSTATUS(status)); } printf("Bye\n"); exit(2);`。\
  `Hello` 必最先；子进程 `!pid=1` 打印 `1`，然后打印 `Bye`，以状态 2 退出；父进程 `!pid=0` 打印 `0`，随后 `waitpid` 等子进程退出后打印退出码 `2`，再打印 `Bye`。`0` 可插在子进程 `1` 之前 / `1` 与 `Bye` 之间 / 子进程 `Bye` 之后（`2` 之前），共 3 种：\
  `Hello, 0, 1, Bye, 2, Bye`；`Hello, 1, 0, Bye, 2, Bye`；`Hello, 1, Bye, 0, 2, Bye`。
]

#hw("8.18 atexit 与 fork 的输出选择")[
  第一次 fork：子进程 P1 执行 `atexit(end)` 注册 `end`（退出时打印 `2`），父进程 P0 不注册；第二次 fork：P0 产生 P0c，P1 产生 P1c（P1c 继承 P1 的 atexit 表）。四个进程的输出控制流：P0 打印 `1`；P0c 打印 `0`；P1 打印 `1` 后退出触发 `2` $->$ `12`；P1c 打印 `0` 后退出触发 `2` $->$ `02`。总输出是 `1`、`0`、`12`、`02` 的合法交错：长度 6、两个 0 两个 1 两个 2；每个 `2` 必须在其所属进程的 `0` 或 `1` 之后；第二个 `2` 之前必须已经分别出现过 `0` 和 `1`。逐项检查：A(112002) 合法（1、1、2、0、0、2）；B(211020) 首字符 2 非法；C(102120) 合法；D(122001) 第二个 2 前没有 0 与之配对，非法；E(100212) 合法。答案 #hl[A、C、E]。
]

#hw("8.19 n 次循环 Fork 的输出行数")[
  `for(i=0;i<n;i++) Fork(); printf("hello\n");`：每轮所有存活进程都 fork，进程数翻倍；$n$ 轮后 $2^n$ 个进程，各打印一行 $->$ #hl[$2^n$ 行]（$n>=1$）。
]

#hw("8.20 用 execve 实现 myls")[
  利用 `main` 的三个参数直接透传：
  ```c
  int main(int argc, char *argv[], char *envp[]) {
      if (execve("/bin/ls", argv, envp) < 0) { perror("execve error"); return 1; }
      return 0;
  }
  ```
  `argv` 原样传给 `/bin/ls`（`argv[0]` 为程序名，其余为参数）；`envp` 原样传递当前环境（`COLUMNS` 等）；`execve` 成功不返回，失败才 `perror` 返回 1。
]

#hw("8.21 waitpid 输出序列")[
  子进程打印 `a` 后 `exit(0)`（不执行 `c`）；父进程打印 `b`，`waitpid` 阻塞等子进程退出后打印 `c`。偏序：`a` 与 `b` 先后任意，但 `c` 必在两者之后。输出 #hl[`abc` 或 `bac`]。
]

#hw("8.22 实现 mysystem")[
  ```c
  int mysystem(char *command) {
      pid_t pid; int status;
      if ((pid = fork()) < 0) return -1;
      if (pid == 0) {                       /* 子进程执行 /bin/sh -c command */
          char *argv[4] = {"sh", "-c", command, NULL};
          execve("/bin/sh", argv, environ);
          exit(127);
      }
      if (waitpid(pid, &status, 0) < 0) return -1;
      if (WIFEXITED(status)) return WEXITSTATUS(status);
      if (WIFSIGNALED(status)) return WTERMSIG(status);
      return status;
  }
  ```
  要点：子进程构造 `{"sh","-c",command,NULL}` 并 `execve("/bin/sh", argv, environ)`；加载失败退出 127；父进程 `waitpid` 回收；正常退出用 `WIFEXITED + WEXITSTATUS` 返回命令退出码；被信号终止用 `WIFSIGNALED + WTERMSIG`。
]

#hw("8.23 信号计数为什么总是 2")[
  Unix 信号的未决（pending）位向量#hl[每种信号只有一位且不排队]。父进程注册 `SIGUSR2` 处理函数；第一个信号到达后进入 handler，内核#hl[隐式阻塞]同类型 `SIGUSR2`，handler 中 `sleep(1)` 期间子进程连续发出的其余 4 个 `SIGUSR2` ：第一个把 pending 位置 1，后续同类型信号因 pending 已为 1 被#key[丢弃]。第一次 handler 返回后解除阻塞，内核发现 pending 仍为 1，再执行一次 handler $->$ `counter` 变成 2；此后再无 pending。父进程 `printf` 时 `counter=2`。结论：#key[不能用信号对事件计数]，需要计数应使用队列/管道/共享内存 + 互斥，或 `sigwait`/实时信号。
]

== 第 9 章 虚拟内存作业（9.11–9.19）

#hw("9.11 地址翻译：VA = 0x027c")[
  示例系统：14 位 VA、12 位 PA、64B 页（$p=6$）；VPN 8 位、VPO 6 位；TLB 4 组 4 路（TLBI 2 位、TLBT 6 位）；缓存 16 行 4B 直接映射（CO 2、CI 4、CT 6）。\
  `0x027c` = `00 0010 0111 1100`：VPN = `0x09`，VPO = `0x3C`；TLBI = `0x09 & 0x3 = 0x1`，TLBT = `0x09 >> 2 = 0x02`。\
  TLB 组 1：tag `0x02` 的条目 Valid=0 $->$ #hl[TLB 未命中]；查页表 PTE 0x09：Valid=1、PPN=`0x17` $->$ #hl[不缺页]。\
  PA = `0x17 << 6 | 0x3C = 0x5C0 + 0x3C = 0x5FC`。\
  PA 拆分：`0x5FC = 0101 1111 1100` $->$ CO = `0`（低 2 位 `00`），CI = 位 5–2 = `1111` = `0xF`，CT = 高 6 位 = `010111` = `0x17`。\
  缓存行 F：Valid=0 $->$ #hl[缓存未命中]，返回字节 `-`（或 Mem）。
]

#hw("9.12 地址翻译：VA = 0x03a9")[
  `0x03a9` = `00 0011 1010 1001`：VPN = `0x0E`，VPO = `0x29`；TLBI = `0x0E & 3 = 0x2`，TLBT = `0x0E >> 2 = 0x03`。\
  TLB 组 2：tag `0x03` 的条目 Valid=0 $->$ TLB 未命中；PTE 0x0E：Valid=1、PPN=`0x11` $->$ 不缺页。\
  PA = `0x11 << 6 | 0x29 = 0x440 + 0x29 = 0x469`。\
  `0x469` 二进制 `0100 0110 1001`：CO = `01` = `0x1`，CI = 位 5–2 = `1010` = `0xA`，CT = 高 6 位 = `010001` = `0x11`。\
  缓存行 A：Valid=1 但 Tag=`0x2D` 不等于 `0x11` $->$ 缓存未命中，返回 `-`。
]

#hw("9.13 地址翻译：VA = 0x0040")[
  `0x0040` = `00 0000 0100 0000`：VPN = `0x01`，VPO = `0x00`；TLBI = `0x1`，TLBT = `0x00`。\
  TLB 组 1 无有效 tag `0x00` 条目 $->$ TLB 未命中；查 PTE 0x01：Valid=0 $->$ #hl[缺页]，PPN 记 `-`；物理地址部分及缓存访问留空（由缺页处理程序调页后重新执行指令）。
]

#hw("9.14 用 mmap 修改文件内容")[
  流程：`open("hello.txt", O_RDWR, 0)` $->$ `fstat(fd, &stat)` 取 `st_size` $->$ `buf = mmap(NULL, stat.st_size, PROT_READ|PROT_WRITE, MAP_SHARED, fd, 0)` $->$ `buf[0] = 'J'` $->$ `munmap(buf, stat.st_size)` $->$ `close(fd)`。关键：`O_RDWR` + `PROT_WRITE` + `MAP_SHARED` 才能写回文件；若 `MAP_PRIVATE` 则写时复制，文件内容不变。完整代码见第 9 章例 9.5 后的作业框。
]

#hw("9.15 隐式空闲链表：块大小与头部值")[
  规则：4 字节头部 + 请求负载，向上取 8 的倍数；已分配块无脚部；头部 = 块大小 | 1。`malloc(3)`：$3+4=7 -> 8$，头 `0x9`；`malloc(11)`：$11+4=15 -> 16$，头 `0x11`；`malloc(20)`：$20+4=24 -> 24$，头 `0x19`；`malloc(21)`：$21+4=25 -> 32$，头 `0x21`。
]

#hw("9.16 显式空闲链表最小块大小")[
  四字节 `pred`/`succ` 指针，头部和脚部各 4 字节（在 4 字节字中），负载非零。任一可分配块必须既能作为已分配块也能作为空闲块：\
  空闲块最小 `4（头）+ 4（pred）+ 4（succ）+ 4（脚） = 16` 字节（单字/双字对齐都满足）。\
  已分配块（含头脚）：`4 + 1 + 4 = 9` $->$ 单字对齐取 12、双字对齐取 16；已分配块（仅头部）：`4 + 1 = 5` $->$ 单字取 8、双字取 8。最大值为 16。所以四种组合最小块大小都是 #hl[16 字节]。
]

#hw("9.19 内存管理与垃圾收集判断")[
  第 1 组：#strong[a 正确]——伙伴系统按 2 的幂分配，请求 $2^(k-1)+1$ 字节时分配 $2^k$，内部碎片接近 50%。b 错（首次适配更快，不需扫描整表）；c 错（边界标记合并基于物理相邻，与空闲链表逻辑顺序无关）；d 错（非伙伴关系的相邻空闲块不能合并，伙伴系统也有外部碎片）。\
  第 2 组：#strong[d 正确]——空闲链表按块大小升序排列时，首次适配遇到的第一个够大的块即最小够用块，与最佳适配等价。a 错（降序首次适配总切最大块，不消除碎片）；b 错（最佳适配按大小排序才有助，按地址排序无助）；c 错（选最小够用块是最佳适配，选最大是最差适配）。\
  第 3 组：#strong[b 正确]——保守垃圾收集器“把一切看起来像指针的东西都当作指针”（值落在已分配块地址范围内的字保守地视为指针，防止错误回收）。
]

== 第 10 章 系统级 I/O 作业（10.6–10.10 + kilo）

#hw("10.6 文件描述符分配输出")[
  进程启动占用 0、1、2；`Open("foo.txt")` 得最小可用 3（fd1=3）；`Open("bar.txt")` 得 4（fd2=4）；`Close(fd2)` 释放 4；`Open("baz.txt")` 重新分配最小可用 4。输出 `fd2 = 4`。
]

#hw("10.7 RIO 块读取复制")[
  在 `cpfile` 基础上把 `Rio_readlineb` 换成带缓冲的 `Rio_readnb`，缓冲改为 `MAXBUF` 字节：
  ```c
  int main(int argc, char **argv) {
      int n; rio_t rio; char buf[MAXBUF];
      Rio_readinitb(&rio, STDIN_FILENO);
      while ((n = Rio_readnb(&rio, buf, MAXBUF)) != 0)
          Rio_writen(STDOUT_FILENO, buf, n);
      exit(0);
  }
  ```
  `Rio_readnb` 读满 MAXBUF 或遇 EOF，返回实际字节数（EOF 返回 0），循环结束；`Rio_writen` 保证写完全部 $n$ 字节。
]

#hw("10.8 fstatcheck")[
  ```c
  int main(int argc, char **argv) {
      struct stat stat; char *type, *readok;
      if (argc != 2) { fprintf(stderr, "usage: %s <descriptor>\n", argv[0]); exit(0); }
      int fd = atoi(argv[1]);
      Fstat(fd, &stat);
      if (S_ISREG(stat.st_mode)) type = "regular";
      else if (S_ISDIR(stat.st_mode)) type = "directory";
      else type = "other";
      if (stat.st_mode & S_IRUSR) readok = "yes"; else readok = "no";
      printf("type: %s, read: %s\n", type, readok);
      exit(0);
  }
  ```
  `Fstat` 接受已打开的文件描述符而不是路径名。
]

#hw("10.9 fstatcheck 3 < foo.txt 的伪代码与 EBADF 原因")[
  shell 在 `fork` 后、`execve` 前处理输入重定向：`int fd = Open("foo.txt", O_RDONLY, 0); Dup2(fd, STDIN_FILENO); Close(fd);`。若 `Open` 得到 fd 3，`Dup2(3, 0)` 把 fd 0 指向 `foo.txt`（fd 3 与 fd 0 共享打开文件项），随后 `Close(3)` 关闭临时描述符 3。`execve("fstatcheck", argv, envp)` 后子进程只保留 fd 0、1、2（和继承的其他已打开 fd），fd 3 已关闭；`fstatcheck` 里 `fstat(3, &stat)` 因 3 未打开返回 `EBADF`（Bad file descriptor）。重定向目标是描述符 0，不是 3。
]

#hw("10.10 用 dup2 让 cpfile 支持可选输入文件（不改原循环）")[
  在第 9 行 `Rio_readinitb(&rio, STDIN_FILENO);` 之前插入：
  ```c
  if (argc == 2) {
      int fd = Open(argv[1], O_RDONLY, 0);
      Dup2(fd, STDIN_FILENO);
      Close(fd);
  }
  ```
  之后原复制循环从 `STDIN_FILENO` 读，而它已被重定向到 `argv[1]`；`argc==1` 时保持终端输入。这是 `dup2` 复用既有代码的典型例子。
]

#hw("10.kilo 源码阅读要点")[
  终端原始模式：`tcgetattr/tcsetattr` 操作 `termios`，关 `ICANON/ECHO/IXON/ISIG`，`VMIN=0, VTIME=1` 让 `read(STDIN_FILENO,&c,1)` 每 100ms 超时返回；追加缓冲 `abuf` 把 VT100 控制序列在用户空间拼好，每帧只调用一次 `write(STDOUT_FILENO, ab.b, ab.len)`；保存文件用 `open(O_RDWR|O_CREAT)`、`ftruncate` 截断旧内容、循环 `write` 写各行并检查返回值（失败 `perror`）。这正是第 10 章“用户级缓冲减少系统调用、检查每个系统调用返回值、一切皆文件”的工程体现。
]

== 第 11 章 网络编程作业（11.6–11.10）

#hw("11.6 让 Tiny 原样返回请求行与请求报头")[
  在 `doit` 中读取请求行后，把请求行与后续每个请求报头逐行拼进 `echo_content` 缓冲区（读到 `\r\n` 空行为止），然后发送 `HTTP/1.0 200 OK`、`Server: Tiny Web Server`、`Content-length: strlen(echo_content)`、`Content-type: text/plain` 与空行，最后 `Rio_writen(fd, echo_content, strlen(echo_content))`。\
  浏览器示例（Chrome 访问 `http://localhost:8000/home.html`）：
  ```http
  GET /home.html HTTP/1.1
  Host: localhost:8000
  Connection: keep-alive
  User-Agent: Mozilla/5.0 ... Chrome/120.0.0.0 Safari/537.36
  Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8
  Accept-Encoding: gzip, deflate, br
  Accept-Language: zh-CN,zh;q=0.9,en;q=0.8
  ```
  版本判断：请求行第三字段为 `HTTP/1.1`。报头含义：`Host` 必须（1.1）指定虚拟主机；`Connection: keep-alive` 请求持久连接；`User-Agent` 客户端/OS 信息；`Accept` 可接受的 MIME 类型及 q 权重；`Accept-Encoding` 可接受的压缩（gzip/deflate/br）；`Accept-Language` 语言偏好；`Upgrade-Insecure-Requests` 偏好 HTTPS；`Sec-Fetch-*` 浏览器附带的请求上下文/目标（防 CSRF）；`Referer`、`Cookie`、`If-Modified-Since` 等见 RFC 2616 对应章节。
]

#hw("11.8 用 SIGCHLD 异步回收 CGI 子进程")[
  原 `serve_dynamic` 在 `Fork` 后 `Wait(NULL)` 同步等待，会阻塞整个顺序服务器；改为：`main` 初始化时 `Signal(SIGCHLD, sigchld_handler)`；handler 用 `while (waitpid(-1, NULL, WNOHANG) > 0);` 循环回收所有已终止子进程，入口保存 `errno`、出口恢复；`serve_dynamic` 删除 `Wait(NULL)`，父进程 `fork` 后立即返回继续 `accept`。子进程继承已重定向的 stdout 套接字在后台独立运行，退出后由内核发 `SIGCHLD` 触发异步回收。注意 `Signal` 封装带 `SA_RESTART`，避免 `accept` 被信号打断返回 `EINTR`。
]

#hw("11.9 用 malloc + rio_readn + rio_writen 替代 mmap 服务静态内容")[
  响应头不变；正文部分改为：
  ```c
  srcp = (char *)Malloc(filesize);
  srcfd = Open(filename, O_RDONLY, 0);
  Rio_readn(srcfd, srcp, filesize);   /* 从文件读满 filesize 字节到堆 */
  Close(srcfd);
  Rio_writen(fd, srcp, filesize);     /* 写到已连接套接字 */
  Free(srcp);
  ```
  `mmap` 版本利用内核页缓存/虚存映射，数据不经过用户缓冲区拷贝，适合大文件；`malloc+readn` 版本更通用、可移植、不依赖 mmap，但多一次内核到用户空间的复制，且需要正确 `Free` 防止泄漏。
]

#hw("11.10 CGI adder 的 HTML 表单与参数兼容")[
  表单 `adder.html`：`<form action="/cgi-bin/adder" method="GET">`，两个 `<input type="text" name="n1">`、`name="n2"` 和提交按钮。浏览器提交 `GET /cgi-bin/adder?n1=15&n2=27 HTTP/1.1`；Tiny 的 `parse_uri` 得到 `cgiargs = "n1=15&n2=27"`，`serve_dynamic` 子进程 `setenv("QUERY_STRING", cgiargs, 1)` 并 `execve` 运行 `adder`。\
  为兼容 `name=value` 形式，adder 在取到 `arg1, arg2` 后再 `strchr(arg1, '=')`，若存在则 `atoi(val+1)`，否则 `atoi(arg1)`；输出 `Content-length`、`Content-type: text/html`、空行与 HTML 正文（`The answer is: 15 + 27 = 42`），最后 `fflush(stdout)`。
]

== 第 12 章 并发编程作业（12.16–12.30）

#hw("12.16 创建并回收 n 个可结合线程")[
  主线程用 `Calloc(n, sizeof(pthread_t))` 分配线程 ID 数组；循环 `Pthread_create(&tid[i], NULL, thread, (void *)(long)i)` 创建 $n$ 个可结合线程；再循环 `Pthread_join(tid[i], NULL)` 逐个回收；最后 `Free(tid)`。按值传 `(void*)(long)i` 避免共享循环变量 `i` 的竞争（若传 `&i`，所有线程读到同一个变量的最终值）。默认创建的是 joinable 线程，不 join 会泄漏资源。实测 5 个线程输出顺序不确定（如 0,3,4,1,2）。
]

#hw("12.17 hellobug：为什么没有输出，怎么改")[
  `Pthread_create(&tid, NULL, thread, NULL); exit(0);`：主线程创建对等线程后立刻调用 `exit(0)`，`exit` 终止#hl[整个进程]（所有线程），对等线程还停在 `Sleep(1)` 就被撤销，因此没有输出（且原版耗时 0.00s 证明没等到 1 秒）。把 `exit(0)` 换成 `Pthread_join(tid, NULL)`（主线程等待对等线程结束）或 `Pthread_exit(NULL)`（只终止主线程，进程等其他线程结束）即可，1 秒后输出 `Hello, world`。区别：join 让主线程存活等待；pthread_exit 让主线程提前退场但进程继续。
]

#hw("12.18 轨迹安全性判定")[
  禁止区 $[L_1,S_1] times [L_2,S_2]$。A `H2,L2,U2,H1,L1,S2,U1,S1,T1,T2`：T2 在 L2..S2 时 T1 进入 L1..S1，临界区重叠 $->$ #hl[不安全]（cnt 最终 1）。B `H2,H1,L1,U1,S1,L2,T1,U2,S2,T2`：T1 完成整个临界区后 T2 才 L2，只在角点相切 $->$ #hl[安全]。C `H1,L1,H2,L2,U2,S2,U1,S1,T1,T2`：T1 停在 L1 时 T2 完整穿过临界区 $->$ #hl[不安全]。
]

#hw("12.19 强读者优先的读者-写者")[
  原第一类读者-写者中最后一个读者 `V(&w)` 可能唤醒等待的读者也可能唤醒写者（弱读者优先）。更强方案引入 `readcnt, readwait, writewait, writing`（`mutex` 保护），`rsem`（读者等待队列，初值 0）、`wsem`（写者等待队列，初值 0）：\
  读者：`P(mutex)`；若 `writing` 则 `readwait++`、`V(mutex)`、`P(rsem)`、`P(mutex)`、`readwait--` 循环；然后 `readcnt++`、`V(mutex)`；读；`P(mutex)`、`readcnt--`、若 `readcnt==0 && writewait>0` 则 `V(wsem)`、`V(mutex)`。\
  写者：`P(mutex)`；当 `writing || readcnt>0 || readwait>0` 时 `writewait++`、`V(mutex)`、`P(wsem)`、`P(mutex)`、`writewait--`；然后 `writing=1`、`V(mutex)`；写；`P(mutex)`、`writing=0`；若 `readwait>0` 则按 `readwait` 个数循环 `V(rsem)` 一次性唤醒全部等待读者，否则若 `writewait>0` 则 `V(wsem)`；`V(mutex)`。\
  正确性：互斥由 `writing/readcnt` 保证（写者要求三者全 0 才进入，读者要求 `writing==0` 才增加 `readcnt`）；写者退出时优先放行全部等待读者，等待写者被唤醒后重新检查 `readwait>0` 会继续等待；不死锁（等待条件都由运行线程满足）。代价：写者饥饿——压测 6 读者 2 写者 3 秒，读者 14 万次、写者 0 次。
]

#hw("12.24 RIO 函数可重入吗")[
  是，RIO 函数既#hl[线程安全]又#hl[可重入]（隐式可重入）。所有状态都在调用者提供的 `rio_t` 结构中（`rio_fd/rio_cnt/rio_bufptr/rio_buf`），函数体内无 `static` 或全局变量；各线程使用各自的 `rio_t` 时访问的是互不相干的内存，符合可重入定义。前提：指针指向非共享数据；若两个线程共享同一个 `rio_t`，`rio_cnt/rio_bufptr` 会被并发修改，读出的字节会错位——连线程安全都不保证。
]

#hw("12.25 echo_cnt 的线程安全与可重入性")[
  `echo_cnt` 是#hl[线程安全但不可重入]的。线程安全：`byte_cnt += n` 与 `printf` 都在 `P(&mutex)/V(&mutex)` 之间，多线程更新串行化；`Pthread_once(&once, init_echo_cnt)` 保证信号量初始化只执行一次（`pthread_once` 自身线程安全）。不可重入：函数访问静态全局 `byte_cnt` 与 `mutex`，依赖跨调用的共享状态；若在信号处理程序中重入，会阻塞在已由自己持有的 `mutex` 上形成自死锁。要可重入需把计数器改为调用者传入参数或线程私有存储，代价是不能跨线程累加。
]

#hw("12.26 用加锁-复制实现 gethostbyname_ts")[
  `gethostbyname` 是第 3 类线程不安全函数（返回指向静态 `hostent` 的指针）。`gethostbyname_ts`：`P(&mutex)`；`shared = gethostbyname(hostname)`；若 NULL 则解锁返回 NULL；否则 `Malloc` 一个 `struct hostent` 并#hl[逐层深拷贝]：`*copy = *shared` 后，`h_name` 用 `Malloc(strlen+1)+strcpy`；`h_aliases` 是 NULL 结尾的 `char*` 数组，先数个数 $n$，`Malloc((n+1)*sizeof(char*))`，逐个复制字符串并置末项 NULL；`h_addr_list` 同样数个数，每项按 `shared->h_length` 字节 `memcpy`，末项 NULL；`V(&mutex)`；返回 `copy`。浅拷贝只复制结构体指针，仍指向静态区会被下一次调用覆盖。函数仍不可重入（静态区共享数据仍存在，只是被锁保护）。调用者负责按相反顺序释放。
]

#hw("12.27 为什么不能在同一个套接字上开两个 stdio 流")[
  `fdopen` 把一个已打开描述符包装成 `FILE*` 流，不复制描述符，两个流的 `fileno` 都是同一个 `sockfd`。`fclose(fpin)` 会关闭 `sockfd`（不管还有 `fpout` 在用），`fpout` 的用户态缓冲尚未刷新；随后 `fclose(fpout)` 刷新缓冲时对已关闭的 fd 写：返回值可能是 `EBADF`，更糟的是主线程 `accept` 已把该 fd 号复用到新客户端连接上，响应数据被发给了另一个客户端（致命竞争，偶发难查）。正确做法：只保留一个流，或使用 RIO/`read/write`；必须两个流时先 `dup` 出各自独立的描述符，并确保每个描述符只关闭一次（`shutdown` 也可用于半关闭）。
]

#hw("12.28 交换两个 V 操作的顺序")[
  #hl[无影响，四种情况都不会死锁]。两个线程都按 `P(s)` 然后 `P(t)` 的顺序申请锁（加锁顺序一致），死锁所需的循环等待不会出现：持有 `t` 等 `s` 的状态不可能发生（拿到 t 前必已持有 s；vice versa）；`V` 不阻塞，只改变 s/t 变为可用的时刻，不改变“谁持有谁等待”的关系。四种释放组合（两个线程各自先 V(s) 或先 V(t)）等价于把进度图里释放点的横/纵坐标互换，禁止区（由加锁顺序决定）不变，轨迹无路可堵。实测四种情况都在约 4ms 内正常结束。只有把某线程加锁顺序改为 `P(t),P(s)` 才会死锁。
]

#hw("12.29 这段程序会死锁吗")[
  线程 1：`P(a);P(b);V(b);P(c);V(c);V(a)`；线程 2：`P(c);P(b);V(b);V(c)`。#hl[不会死锁]。分析每个线程阻塞时持有的锁：\
  线程 1 申请 b 时持有 a；申请 c 时（已 V(b)）只持有 a。线程 2 申请 b 时持有 c，之后不再申请任何新锁。\
  可能的等待关系：T1 等 b（T2 持有 b 时要 T2 等 ... T2 只可能等 b，无法持有 b 还等别的）；T2 等 b（T1 持有 b 时 T1 正在 `P(b);V(b)` 区间，不再等待其他锁，会释放）；T1 等 c（T2 持 c 时 T2 会申请 b 并释放，不形成环）。等待图中无环，故不死锁。实测两线程正常结束（约 6.7ms）。这与 12.30 相反：12.30 中线程 2 先 c 后 b、线程 3 先 b 后 a，锁顺序在不同线程间相反，才会形成循环等待。
]

#hw("12.30 三线程死锁程序")[
  初始 $a=b=c=1$。\
  A. 同时占用的锁对：线程 1：$(a,b)$（`P(a);P(b)` 到 `V(b)`）与 $(a,c)$（`P(c)` 到 `V(c)`）；线程 2：$(c,b)$（`P(c);P(b)` 到 `V(b)/V(c)`）；线程 3：$(b,a)$（`P(b)` 到 `V(a)/V(b)`）；其余单独持有没有成对。\
  B. 按 $a<b<c$ 的加锁顺序规则：线程 1 的 $a->b$、$a->c$ 合法；线程 2 的 $c->b$ 违法（先拿大后拿小）；线程 3 的 $b->a$ 违法。答案：线程 2 与线程 3。\
  C. 三组偏序 $a->b$、$a->c$、$c->b$、$b->a$ 含环 $a->b->a$，无法通过给锁编号得到全序；必须改写申请顺序。例如取 $a<b<c$：线程 2 把 `P(c);P(b)` 改为 `P(b);P(c)`（并保持释放顺序合理），线程 3 把 `P(b);P(a)` 改为 `P(a);P(b)`；改写后每个线程在等待新锁时持有的锁编号都小于申请中的锁，等待边单向递增，不可能成环。实测原程序卡死被 timeout 杀（退出码 143），改写后正常结束。
]

#note("本章作业对应的可运行代码（hwk/code12）")[
  `hello.c`、`hellobug.c`、`hellofix.c` 分别对应 12.16、12.17 原版与两种修复；`order28.c` 跑 12.28 的四种释放顺序；`rw.c` 是 12.19 读者优先实现并统计读写次数/互斥违规；`deadlock29.c`、`deadlock30.c` 对比无死锁与死锁。编译：`make`（`gcc -Wall -Wextra -O2 -g -pthread`）。运行 12.29/12.30 时可用 `timeout 3 ./deadlock30` 观察卡死。
]
