#import "template.typ": *

= 第 7 章 链接 <ch7>

#chhead(
  [多个 `.o` 如何合成一个可执行文件？符号引用怎样绑定到唯一定义，引用地址怎样修补？],
  [`.c` $->$ 翻译器(cpp/cc1/as) $->$ `.o`（ELF：`.text/.data/.bss/.symtab/.rel.*`）$->$ #hl[符号解析]（强弱规则）$->$ #hl[重定位]（PC32/32）$->$ 可执行文件；复用走静态库 `.a` / 共享库 `.so`；拦截走库打桩],
  [三类目标文件、ELF 各节、global/external/local、强弱符号规则 1/2/3、静态库必须放命令行右侧、三种打桩的机制与关键词],
  [`R_X86_64_PC32` / `R_X86_64_32` 补丁值计算，并用“下一条指令地址 + 值 = 目标”反验],
 [用 ELF 结构解释为何 `.bss` 不占文件空间、为何要分节；用符号规则解释链接错误/静默覆盖],
  [PIC 与 GOT、PIE/ASLR、动态链接器加载过程、mylib 归档格式（扩展）],
  [第 3 章 x86-64 的 `call/lea` 寻址；C 编译四步]
)

#thm("一句话结论")[
  链接器只做两件事：#hl[符号解析]（每个符号引用绑定到恰好一个定义）+ #hl[重定位]（合并同类节、分配运行时地址、修补所有引用）。链接可在#hl[编译时]（静态库）、#hl[加载时]（共享库）、#hl[运行时]（`dlopen`）发生。
]




== 7.1 链接概述与 ELF 目标文件

=== 从源文件到可执行文件

#example("贯穿全章的例子")[
  #strong[题目]：已知 `main.c` 定义全局数组 `int array[2] = {1, 2}` 并调用 `sum(array, 2)`，`sum.c` 定义 `int sum(int *a, int n)` 循环累加。执行 `gcc -Og -o prog main.c sum.c` 后生成 `prog`。说明从两个源文件到可执行文件要经过哪四个阶段、链接器 `ld` 完成哪两件事，并指出 `main.o`、`sum.o`、`prog` 分别属于哪类目标文件。

  #grid(
    columns: (1fr, 1fr),
    gutter: 12pt,
    [
      ```c
      /* main.c */
      int sum(int *a, int n);
      int array[2] = {1, 2};
      int main() {
          int val = sum(array, 2);
          return val;
      }
      ```
    ],
    [
      ```c
      /* sum.c */
      int sum(int *a, int n) {
          int i, s = 0;
          for (i = 0; i < n; i++)
              s += a[i];
          return s;
      }
      ```
    ],
  )
  编译并链接：`linux> gcc -Og -o prog main.c sum.c`，然后 `./prog`。
]

#figbox("图 7-1 链接过程：翻译器与链接器")[
  主程序 `main.c` $->$（翻译器 cpp/cc1/as）$->$ `main.o`；`sum.c` $->$ `sum.o`；
  链接器 `ld` 把 `main.o`、`sum.o` 与所需库合并 $->$ 完全链接的可执行目标文件 `prog`（包含 `main.c` 与 `sum.c` 的全部代码和数据）。
  #align(center)[#text(size: 8.8pt, fill: rgb("#7A8699"))[`gcc -Og -o prog main.c sum.c` 内部依次调用 cpp、cc1、as、ld]]
]

#defn("链接器（Linker）的两个步骤")[
  + #strong[符号解析（Symbol resolution）]：程序定义和引用符号（全局变量与函数）。符号定义由汇编器存放在目标文件的符号表 `.symtab` 中，每个表项含名字、大小、位置。链接器把#hl[每个符号引用]与#hl[恰好一个符号定义]关联起来。
  + #strong[重定位（Relocation）]：把各个 `.o` 的同类节（`.text` 与 `.text`、`.data` 与 `.data`）合并；把符号从各自 `.o` 中的相对位置重定位到可执行文件中的最终绝对内存地址；修改所有对这些符号的引用，使其指向新位置。
]

#method("为什么要链接：模块化 + 效率")[
  + #strong[模块化]：程序可以写成多个小源文件，而不是一个巨大文件；公共函数可以打包成库（数学库、标准 C 库），按需复用。
  + #strong[时间效率（分离编译）]：改一个源文件，只需重新编译它再重新链接，不必重编其他源文件。
  + #strong[空间效率（库）]：库把公共函数聚合成一个文件；但可执行文件和运行内存映像#hl[只包含程序实际用到的函数]（静态库按需提取成员）。
]

=== 三类目标文件与 ELF 格式

#table(
  columns: (1.1fr, 1.45fr, 1.7fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([目标文件类型], [扩展名], [说明]),
  [可重定位目标文件], [`.o`], [由且仅由一个 `.c` 源文件生成；代码和数据可与其他 `.o` 合并成可执行文件],
  [可执行目标文件], [`a.out` / 无扩展名], [代码和数据可直接复制到内存并执行],
  [共享目标文件（共享库）], [`.so`], [特殊类型的可重定位目标文件，可在#hl[加载时]或#hl[运行时]动态加载并链接；Windows 称 DLL],
)

#defn("ELF（Executable and Linkable Format）")[
  ELF 是 Linux/x86-64 上目标文件的标准二进制格式，#hl[三种目标文件统一使用同一种格式]。用 `readelf -S` 查看节头表，`readelf -l` 查看段头表，`nm` 查看符号表，`objdump -d -r` 反汇编并显示重定位条目。
]

#figbox("图 7-2 ELF 目标文件的典型结构（自上而下）")[
  #table(
    columns: (1.2fr, 4.1fr),
    align: (left, left),
    stroke: none,
    [ELF 头], [字长、字节序、文件类型（`.o`/`exec`/`.so`）、机器类型等],
    [段头表（Program header table）], [#key[仅可执行文件必需]：描述内存段，告诉加载器把哪些段映射到虚拟地址空间],
    [`.text`], [已编译的机器代码，只读、可执行（R-X）],
    [`.rodata`], [只读数据：跳转表、字符串常量、`const` 数据等],
    [`.data`], [已初始化的#hl[全局和静态]变量，可读可写（RW）],
    [`.bss`], [未初始化（或初始化为 0）的全局和静态变量；#key[只占节头不占磁盘空间]，运行时用 0 填充。"Block Started by Symbol" / "Better Save Space"],
    [`.symtab`], [符号表：函数和静态变量名、节名与位置；重定位时使用，不加载进内存],
    [`.rel.text`], [`.text` 中需要修改的位置及其重定位信息（引用外部符号的指令）],
    [`.rel.data`], [`.data` 中指针数据的重定位信息],
    [`.debug`], [符号调试信息，`gcc -g` 才有],
    [节头表（Section header table）], [每个节的名字、偏移、大小；#key[可重定位文件必需]（可执行文件通常靠节头表做调试）],
  )
]

#note(".bss 与 .data 的区别（必考）")[
  `int a = 5;` $arrow$ `.data`（占据文件空间，存 5）；`int b;`（或 `static int b;`）$arrow$ `.bss`（文件不存内容，只记大小，程序加载时由内核清零）。`int c = 0;` 按教材语义也归零初始化；实际编译器常把“零初始化的全局/静态变量”放进 `.bss` 省空间。`symtab` 中的 `Ndx` 字段用 `COM` 表示未分配位置的未初始化全局变量（老式 `-fcommon`），`UND` 表示未定义。
]

#example("实验一：用工具看目标文件（main.o / sum.o）")[
  #strong[题目]：给定 `main.c`（定义全局 `int array[2]={1,2}` 并调用 `sum(array,2)`）与 `sum.c`，执行 `gcc -Og -Wall -c main.c sum.c` 后得到下列 `nm` 输出。指出 `array`、`main`、`sum` 各自的符号类型（D/T/U）及所在节，并说明为什么 `sum` 在 `main.o` 中是未定义的。
  ```text
  linux> nm main.o sum.o
  main.o:
  0000000000000000 D array
  0000000000000000 T main
                   U sum
  sum.o:
  0000000000000000 T sum
  ```
  符号字母含义：`T` = 定义在 `.text` 的全局函数；`D` = 定义在 `.data` 的已初始化全局变量；`U` = 未定义（本模块只引用，等待链接器解析）；`B` = `.bss`；`t/d/b` 小写表示局部符号。
  `readelf -S main.o` 可见 `.text`（`PROGBITS, AX`）、`.data`（`PROGBITS, WA`）、`.bss`（`NOBITS, WA`，所以不占文件空间）、`.symtab`、`.strtab`、`.rela.text`（`RELA`，重定位表）。
  `objdump -d -r main.o` 可见 `lea 0x0(%rip),%rdi` 后面标着 `R_X86_64_PC32 array-0x4`，`call` 后面标着 `R_X86_64_PLT32 sum-0x4`——这些 `00 00 00 00` 就是留给链接器填的占位符。
]

#method("四条 GCC 命令到底做了什么")[
  #table(
    columns: (1.4fr, 1.3fr, 2.3fr),
    align: (left, left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([命令], [产物], [说明]),
    [`gcc -E test.c -o test.i`], [`.i` 预处理文件], [展开 `#include`、宏，删除注释],
    [`gcc -S test.i -o test.s`], [`.s` 汇编文件], [编译成汇编语言],
    [`gcc -c test.s -o test.o`], [`.o` 目标文件], [汇编成机器码 + 符号表 + 重定位条目],
    [`gcc test.o -o test`], [可执行文件], [链接：符号解析 + 重定位],
  )
]
#extend("binutils 工具箱（实验常用）")[
  `nm` 看符号；`readelf` 看 ELF 头/节/段/重定位；`objdump -d -r` 反汇编 + 重定位；`ar -t/-r/-s` 查看/打包/建索引静态库；`ldd` 查看动态依赖；`strip` 删除符号表；`file` 识别文件类型。现代 Linux 上 `gcc` 默认生成 PIE（位置无关可执行文件），重定位类型常见 `R_X86_64_PC32` 或 `R_X86_64_PLT32`；`-no-pie` 生成固定地址（如 `0x400000` 起）的经典布局。
]

== 7.2 符号与符号解析

=== 三种链接器符号

#defn("符号的三种类别")[
  + #strong[全局符号（Global）]：由模块 `m` 定义、可被其他模块引用的符号。例如非 `static` 的 C 函数、非 `static` 的全局变量。
  + #strong[外部符号（External）]：由模块 `m` 引用、但由其他模块定义的全局符号（在 `.symtab` 中是 `UND`）。
  + #strong[局部符号（Local）]：由模块 `m` 定义且只被 `m` 引用的符号。例如带 `static` 属性的函数和全局变量。
  #key[局部链接器符号不是程序中的局部自动变量！] 函数内的非 `static` 局部变量 `temp`、`i`、`s` 放在栈上，由编译器管理，在符号表中#hl[没有条目]。
]

#example("局部 static 变量：同名不冲突")[
  #strong[题目]：函数 `f` 中定义 `static int x = 0;`，函数 `g` 中定义 `static int x = 1;`，两个 `x` 同名。判断链接时是否冲突；说明编译器如何在符号表中区分它们，以及两个 `x` 分别位于哪个节。

  ```c
  int f() { static int x = 0; return x; }
  int g() { static int x = 1; return x; }
  ```
  编译器在 `.data` 中为两个 `x` 各分配空间，并在符号表里生成唯一名字的#hl[局部符号] `x.1` 和 `x.2`，所以不会冲突。`static int x = 0;` / 未初始化的局部静态变量可放 `.bss`，`static int x = 1;` 放 `.data`。
]

#example("符号表练习：swap.o（作业 7.6）")[
  #strong[题目]：已知下列 `swap.c` 被编译为 `swap.o`，且 `buf` 定义在模块 `m.o` 的 `.data` 节。对 `buf`、`bufp0`、`bufp1`、`swap`、`temp`、`incr`、`count` 七个符号，逐个判断是否在 swap.o 的 `.symtab` 中有条目；若有，指出符号类型（局部/全局/外部）、定义该符号的模块以及所在节。

  ```c
  extern int buf[];              /* 引用外部全局 buf */
  int *bufp0 = &buf[0];          /* 已初始化全局指针 */
  static int *bufp1;             /* 静态未初始化全局指针 */
  static void incr() {
      static int count = 0;      /* 静态局部变量 */
      count++;
  }
  void swap() {
      int temp;                  /* 自动变量：无符号表条目 */
      incr();
      bufp1 = &buf[1];
      temp = *bufp0;
      *bufp0 = *bufp1;
      *bufp1 = temp;
  }
  ```
  #table(
    columns: (0.7fr, 1.0fr, 0.9fr, 1.0fr, 0.8fr),
    align: center,
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([符号], [`.symtab` 条目？], [符号类型], [定义模块], [所在节]),
    [`buf`], [是], [外部 External], [m.o], [`.data`],
    [`bufp0`], [是], [全局 Global], [swap.o], [`.data`],
    [`bufp1`], [是], [局部 Local], [swap.o], [`.bss`],
    [`swap`], [是], [全局 Global], [swap.o], [`.text`],
    [`temp`], [#key[否]], [—], [—], [栈，不在符号表],
    [`incr`], [是], [局部 Local], [swap.o], [`.text`],
    [`count`], [是], [局部 Local], [swap.o], [`.data`],
  )
  #note("关于 count 的节")[教材把显式写出的 `static int count = 0;` 归入 `.data`；实际 GCC 对零初始化静态变量常放 `.bss`。考试按教材答 `.data`，并可注明编译器优化。]
]

=== 强弱符号与多重定义规则

#defn("强符号 vs 弱符号")[
  #strong[强符号（Strong）]：函数、已初始化的全局变量；#strong[弱符号（Weak）]：未初始化的全局变量。链接器按下列三步处理重名符号：
]

#method("链接器的符号规则（必须背）")[
  + #strong[规则 1]：不允许两个强符号同名 $arrow$ #key[链接错误（multiple definition）]。
  + #strong[规则 2]：一个强符号 + 多个弱符号同名 $arrow$ #hl[选强符号]；对弱符号的引用解析到强符号。
  + #strong[规则 3]：多个弱符号同名 $arrow$ #hl[任选一个]（可以用 `gcc -fno-common` 让未初始化全局变量进入 `.bss` 从而禁止多个弱定义合并；新 GCC 已默认 `-fno-common`，此时两个 `int x;` 也会报多重定义错）。
]

#example("链接器 puzzle（课件 7.7 节）")[
  #strong[题目]：下表给出 5 组（A–E）两个模块中的同名符号定义（`p1`、`p2` 为强符号）。对每组判断链接器按强/弱符号规则如何处理（链接错误、选强符号、还是任选弱符号）；并说明 B、C 中写 `double x` 为何可能覆盖相邻的 `int y`。

  #table(
    columns: (0.45fr, 1.55fr, 1.55fr, 1.9fr),
    align: (center, left, left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([编号], [模块 1], [模块 2], [结果]),
    [A], [`int x; p1(){}`], [`int x; p2(){}`], [两个弱符号 $arrow$ 任选一个（现代 `-fno-common` 下报多重定义）；都指向同一个未初始化 `int`],
    [B], [`int x; int y; p1(){}`], [`double x; p2(){}`], [两个弱符号 $arrow$ 任选；若选 `double x`，`p2` 写 `x`（8 字节）会覆盖 `y`。#key[Evil]!],
    [C], [`int x=7; int y=5; p1(){}`], [`double x; p2(){}`], [强 `int x=7` + 弱 `double x` $arrow$ 选强符号；`p2` 按 `double` 写 `x` 仍会覆盖 `y`。#key[Nasty]!],
    [D], [`int x=7; p1(){}`], [`int x; p2(){}`], [强 + 弱 $arrow$ 都引用已初始化的 `x=7`],
    [E], [`int x; p1(){}`], [`p1(){}`], [两个强符号 `p1` $arrow$ #key[链接时报错]],
  )
]

#warn("全局变量的四条规定")[
  #hl[能不用全局变量就不用]；非用不可时：#strong[能用 `static` 就用]（变局部符号，避免与其他模块冲突）；#strong[定义时初始化]（成为强符号）；#strong[引用外部变量时用 `extern`]（只声明，不定义）。典型事故：两个模块各自定义同名全局变量，链接器静默合并，运行时一个改写了另一个；或者一个 `double` 覆盖相邻 `int`。
]

#method("符号解析做题步骤")[
  + 先给每个模块里的函数/全局变量打标签：强（已初始化全局/函数）还是弱（未初始化全局）还是局部（`static`）还是外部（`extern` / 只有声明）。
  + 对每个同名符号套三种规则：强+强 $->$ 错；强+弱 $->$ 强；弱+弱 $->$ 任选/未知。
  + 再检查类型与大小是否一致：若强弱类型不同（`int` vs `double`），引用仍指向被选中的定义，但不同模块按各自声明的类型访问同一地址 $->$ #key[静默越界覆盖]。
]

== 7.3 重定位

=== 重定位条目

符号解析完成后，链接器知道每个符号的最终运行时地址。接下来对每个需要修改的引用，依据 `Elf64_Rela` 重定位条目修补：
`r.offset`（被修改字段在节内的偏移）、`r.symbol`（目标符号）、`r.type`（重定位类型）、`r.addend`（加数）。

#example("objdump -r -d main.o 看到的两个重定位条目")[
  #strong[题目]：已知 `main.c` 中定义 `int array[2] = {1, 2}` 并调用外部函数 `sum`；下列是 `main.o` 的反汇编与重定位条目。指出偏移 `a` 与 `f` 处的重定位类型分别是绝对还是 PC 相对；说明 `sum-0x4` 中 `-4` 的来源；若 `.text` 基址为 `0x4004d0`、`ADDR(sum)=0x4004e8`、`ADDR(array)=0x601018`，计算两条引用应写入的值并反验。

  ```text
  0000000000000000 <main>:
     0:   48 83 ec 08        sub    0x8,%rsp
     4:   be 02 00 00 00     mov    0x2,%esi
     9:   bf 00 00 00 00     mov    0x0,%edi       # %edi = &array
                        a: R_X86_64_32 array          # 32 位绝对地址重定位
     e:   e8 00 00 00 00     callq  13 <main+0x13>   # sum()
                        f: R_X86_64_PC32 sum-0x4      # 32 位 PC 相对重定位
    13:   48 83 c4 08        add    0x8,%rsp
    17:   c3                 retq
  ```
  注意：`R_X86_64_32` 是 32 位#hl[绝对]地址，`R_X86_64_PC32` 是 32 位#hl[PC 相对]地址（课件 PPT 备注写反了，以 ELF 规范与 CS:APP 为准）。`callq` 指令在 `0xe`，4 字节操作数在 `0xf`，`addend = -4` 是为了抵消“PC 指向下一条指令”与“操作数字段本身占 4 字节”的差异。
]

#thm("重定位算法（CS:APP 图 7.10）")[
  设 `r` 是重定位条目，`ADDR(s)` 为节运行时起始地址，`ADDR(r.symbol)` 为符号运行时地址：
  #keyeq[
    #strong[PC 相对引用（`R_X86_64_PC32` / `PLT32`）]：
    $ "refaddr" = "ADDR"(s) + r."offset", quad *"refptr" = "ADDR"(r."symbol") + r."addend" - "refaddr" $
    #strong[绝对引用（`R_X86_64_32`）]：
    $ *"refptr" = "ADDR"(r."symbol") + r."addend" $
  ]
  其中 `*refptr` 是链接器写入被修改字段的值。对 `R_X86_64_PC32`，`refaddr` 是重定位字段本身的地址，`addend` 通常为 $-4$。
]

#example("一步步算：main.o 的 array 与 sum")[
  #strong[题目]：假设链接器把 `.text` 放在 `0x4004d0`，`sum` 重定位到 `0x4004e8`，`array` 重定位到 `0x601018`。分别对 `main.o` 中 `array`（`R_X86_64_32`，`r.offset=0xa`；绝对重定位不显示 addend）与 `sum`（`R_X86_64_PC32`，`r.offset=0xf`，`addend=-4`）计算应写入的值，并用下一条指令地址反验。
  + `array`（`R_X86_64_32`，`r.offset=0xa`，`addend=-4`）：`*refptr = 0x601018 + (-4) = 0x601014`？— 注意教材 `R_X86_64_32` 的 addend 实际为 0（objdump 对绝对重定位不显示 addend），所以 `*refptr = 0x601018`。反汇编显示 `mov 0x601018,%edi`。若按 `addend=-4` 的 PC 相对公式（现代 PIE 的 `lea`）：`refaddr = 0x4004d0 + 0xa = 0x4004da`，`*refptr = 0x601018 - 4 - 0x4004da = 0x200B3A`；CPU 取下一条指令地址 `0x4004de + 0x200B3A = 0x601018`，正好指向 `array`。
  + `sum`（`R_X86_64_PC32`，`r.offset=0xf`，`addend=-4`）：`refaddr = 0x4004d0 + 0xf = 0x4004df`；
    `*refptr = 0x4004e8 - 4 - 0x4004df = 0x5`。
    反汇编为 `4004de: e8 05 00 00 00  callq 4004e8 <sum>`。验证：下一条指令地址 `0x4004e3 + 0x5 = 0x4004e8`。课件写作 `0x4004e8 = 0x4004e3 + 0x5`。
]

#method("PC 相对重定位四步（考场必用）")[
  + 写出引用地址 `refaddr = ADDR(s) + r.offset`（`r.offset` 是操作数字段的偏移，不是指令起始偏移）。
  + 代入 `补丁值 = S + A - refaddr`，其中 `S = ADDR(symbol)`、`A = r.addend`（通常 $-4$）。
  + 转成十六进制，按小端序写进机器码（如 `0x5` 写成 `05 00 00 00`）。
  + 反验：`下一条指令地址 + 补丁值 = S`（下一条指令地址 = 指令起始 + 指令长度；`call rel32` 长 5 字节）。
]

#note("作业 7.12 答案")[
  `m.o` 中 `swap` 的重定位条目：`r.offset=0xa`，`r.type=R_X86_64_PC32`，`r.addend=-4`。
  A. `ADDR(.text)=0x4004e0`、`ADDR(swap)=0x4004f8`：`refaddr=0x4004ea`，值 `0x4004f8 - 4 - 0x4004ea = 0x0A`；下一条指令 `0x4004ee + 0xA = 0x4004f8`。
  B. `ADDR(.text)=0x4004d0`、`ADDR(swap)=0x400500`：`refaddr=0x4004da`，值 `0x400500 - 4 - 0x4004da = 0x22`；验证 `0x4004de + 0x22 = 0x400500`。
]

#example("实验二：PIE 下的手算与机器码对照")[
  #strong[题目]：实验二（PIE）中 `main=0x1129`、`sum=0x1150`、`array=0x4010`；重定位分别为 `array`：`r.offset=0x10, R_X86_64_PC32, addend=-4`；`sum`：`r.offset=0x15, R_X86_64_PC32, addend=-4`。求两条引用应写入的值，并对照 `lea`/`call` 机器码反验目标地址。
  + `array`：`r.offset=0x10` $->$ `refaddr=0x1139`，值 `0x4010 - 4 - 0x1139 = 0x2ED3`，机器码 `48 8d 3d d3 2e 00 00`（`lea 0x2ed3(%rip),%rdi`）；验证 `0x113d + 0x2ed3 = 0x4010`。
  + `sum`：`r.offset=0x15` $->$ `refaddr=0x113e`，值 `0x1150 - 4 - 0x113e = 0x0E`，机器码 `e8 0e 00 00 00`；验证 `0x1142 + 0x0e = 0x1150`。
  用脚本 `calc.py` 批量验算全部 PASS——手算与 `objdump -d` 完全一致。
]

=== 加载可执行目标文件

#figbox("图 7-3 可执行文件被加载后的内存映像（经典非 PIE 布局）")[
  #table(
    columns: (1.65fr, 1.05fr, 2.4fr),
    align: (left, left, left),
    stroke: none,
    [内核虚拟内存], [高地址], [用户代码不可见],
    [共享库内存映射区], [ ], [如 `libc.so`，由动态链接器映射],
    [运行时堆（`brk` 指向堆顶）], [ ], [`malloc` 通过 `sbrk` 扩展],
    [未使用], [ ], [ ],
    [用户栈（运行时创建）], [低地址], [`%rsp` 指示栈顶，向下增长],
    [未使用], [ ], [ ],
    [读/写数据段（`.data`, `.bss`）], [ ], [从可执行文件加载],
    [只读代码段（`.init`, `.text`, `.rodata`）], [`0x400000`], [从可执行文件加载],
  )
  ```text
  可执行文件                       内存
  ELF头 / 段头表   ──加载器──▶   按段映射（只读代码段从 0x400000 起）
  .text .rodata .init             只读/可执行
  .data .bss                      读/写
  .symtab .debug                  不加载进内存
  ```
  `.symtab` 与 `.debug` 不参与运行；段头表（Program header table）告诉内核如何把文件“拍”进虚拟地址空间（第 9 章会看到它通过 `mmap` 实现）。
]

== 7.4 静态库

=== 为什么需要库

#note("打包公共函数的两种笨办法")[
  办法 1：把所有函数放进一个源文件 $->$ 链接器把巨大目标文件链进程序，时间和空间都浪费。
  办法 2：每个函数一个源文件 $->$ 程序员必须显式链接正确的二进制文件，繁琐易错。
  #hl[静态库（`.a` 归档文件）]：把相关 `.o` 打成一个文件并带#hl[索引（archive index）]，链接器在归档里按需查找能解析未解析引用的成员文件。
]

#example("创建与使用静态库（实验三）")[
  #strong[题目]：实验三用下列命令打包静态库并链接 `main2.o`（`main2.c` 只调用 `addvec`）。问：`prog2c` 的符号表中是否会出现 `multvec`？`ldd prog2c` 输出什么？说明链接器按需提取归档成员与命令行顺序规则（库放在目标文件右侧）。

  ```bash
  gcc -c addvec.c multvec.c            # 生成 addvec.o multvec.o
  ar rcs libvector.a addvec.o multvec.o # 打包 + 建索引（r 替换/插入，c 创建，s 写索引）
  ar -t libvector.a                     # 列出成员
  gcc -static -o prog2c main2.o ./libvector.a
  # 或：gcc -static -o prog2c main2.o -L. -lvector
  ```
  `main2.c` 只调用 `addvec`；最终可执行文件里 `nm prog2c | grep addvec` 有 `addvec`（以及 `addcnt` 之类），#key[没有 `multvec`]——链接器只提取被引用符号所在的归档成员，未用到的 `multvec.o` 不参与链接，所以空间高效。
  系统自带：`libc.a`（C 标准库，I/O、内存分配、字符串、时间、随机数等，上千个 `.o`）、`libm.a`（数学库）。`ar -t libc.a` 查看成员。
]

#thm("链接器解析静态库的算法（命令行顺序敏感）")[
  + 按#hl[命令行从左到右]扫描每个 `.o` 与 `.a` 文件，维护一个#hl[未解析引用集合 U]（以及已定义符号集合）。
  + 遇到 `.o`：把它的定义加入已定义集合，把它引用的外部符号加入 U（能由已有定义解析的立即消去）。
  + 遇到 `.a`：反复扫描归档索引，只要某个成员定义了 U 中的符号，就把该 `.o` 提取出来链接，并更新 U；直到没有成员能解析 U 为止。
  + 扫描结束若 U 非空 $arrow$ #key[链接错误 undefined reference]。
]

#warn("库必须放在命令行最后（依赖它的目标文件之后）")[
  ```bash
  gcc -L. libtest.o -lmine   # ✔ 先看到 libtest.o 的未解析引用，再扫描 libmine.a 解析
  gcc -L. -lmine libtest.o   # ✘ 扫描 -lmine 时 U 为空，什么都不提取；再扫 libtest.o 才发现 undefined reference to 'libfun'
  ```
  记住：`-Ldir` 添加搜索目录，`-lname` 等价于 `libname.a`（或 `.so`，优先共享库）；`-static` 强制静态链接。
]

#example("作业 7.10：依赖图求最少命令行")[
  #strong[题目]：约定 `a -> b` 表示 `a` 引用 `b` 定义的符号，`.a` 为静态库。对下表 A/B/C 三种依赖关系，分别给出使静态链接器能解析所有符号引用的最少命令行，并说明为什么有些库需要重复写。
  #table(
    columns: (0.45fr, 1.5fr, 2.2fr),
    align: (center, left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([编号], [依赖关系], [最小命令行 / 理由]),
    [A], [p.o $->$ libx.a $->$ p.o], [`gcc p.o libx.a`；libx.a 对 p.o 的回引用由已扫描过的 p.o 定义解析],
    [B], [p.o $->$ libx.a $->$ liby.a，liby.a $->$ libx.a], [`gcc p.o libx.a liby.a libx.a`；liby.a 又需要 libx.a，必须再扫一遍 libx.a],
    [C], [p.o $->$ libx.a $->$ liby.a $->$ libz.a，liby.a $->$ libx.a $->$ libz.a], [`gcc p.o libx.a liby.a libx.a libz.a`；依次解析 x、y、再 x、最后 z],
  )
]

== 7.5 共享库与动态链接

#note("静态库的三个缺点")[
  存储的可执行文件重复（每个函数都要一份 libc 代码）；运行的可执行文件重复（多个进程内存里各有一份）；系统库修一个小 bug 要求每个应用重新链接。
]

#defn("共享库（Shared Library）")[
  包含代码和数据的#hl[目标文件]，在#hl[加载时]或#hl[运行时]被动态加载并链接进应用。Linux 上为 `.so`，Windows 上为 DLL。共享库代码可被多个进程共享（依靠第 9 章虚拟内存把不同进程的虚拟页映射到同一物理页）。编译：`gcc -shared -fpic -o libvector.so addvec.c multvec.c`（`-fpic` 生成位置无关代码，`-shared` 生成共享目标文件）。
]

=== 加载时链接（load-time linking）

#figbox("图 7-4 加载时动态链接流程")[
  #align(center)[
    #text(size: 9.2pt)[`main2.c` $->$（翻译器）$->$ `main2.o` + `libvector.so` / `libc.so` $->$（链接器 ld）$->$ 部分链接的可执行文件 `prog2l`（含重定位与符号表信息，不含库代码）$->$（加载器 execve 加载）$->$ 动态链接器 `ld-linux.so` 把 `libvector.so`/`libc.so` 代码和数据映射进内存并完成重定位 $->$ 内存中完全链接的可执行程序]
  ]
  #align(center)[#text(size: 8.8pt, fill: rgb("#7A8699"))[`gcc -o prog2l main2.o ./libvector.so`]]
]

#note("加载时链接的关键点")[
  Linux 下这是最常见情形，由动态链接器 `ld-linux.so` 自动完成；标准 C 库 `libc.so` 通常动态链接。可执行文件里 #key[没有把库代码复制进来]，只保留“需要哪些库、哪些重定位”的信息；加载时找出库并映射到共享区域，再修补重定位。所以修 bug 只需替换 `.so`，无需重链接应用（只要 ABI 兼容）。
]

=== 运行时链接（run-time linking）

#example("dlopen / dlsym / dlclose（dll.c）")[
  #strong[题目]：分析下列 `dll.c`：它用 `dlopen("./libvector.so", RTLD_LAZY)` 打开共享库，用 `dlsym(handle, "addvec")` 取函数指针并调用 `addvec(x,y,z,2)`，最后 `dlclose(handle)`。说明它属于加载时链接还是运行时链接、编译命令为何要加 `-ldl`（以及 `-rdynamic`）、`ldd prog2r` 是否会列出 `libvector.so`，以及 `dlsym` 失败应如何检测。

  ```c
  #include <stdio.h>
  #include <stdlib.h>
  #include <dlfcn.h>
  int x[2] = {1, 2}, y[2] = {3, 4}, z[2];
  int main() {
      void *handle;
      void (*addvec)(int *, int *, int *, int);
      char *error;
      handle = dlopen("./libvector.so", RTLD_LAZY);   /* 运行期加载共享库 */
      if (!handle) { fprintf(stderr, "%s\n", dlerror()); exit(1); }
      addvec = dlsym(handle, "addvec");               /* 查符号地址 */
      if ((error = dlerror()) != NULL) { fprintf(stderr, "%s\n", error); exit(1); }
      addvec(x, y, z, 2);
      printf("z = [%d %d]\n", z[0], z[1]);
      if (dlclose(handle) < 0) { fprintf(stderr, "%s\n", dlerror()); exit(1); }
      return 0;
  }
  ```
  编译：`gcc -rdynamic -o prog2r dll.c -ldl`（`-rdynamic` 让可执行文件的全局符号进入动态符号表，便于 `dlsym` 查找；新版 glibc 有时不加也能跑）。`RTLD_LAZY` 表示调用库中函数时再解析符号。典型用途：软件分发（按需加载插件）、高性能 Web 服务器、运行时库打桩。
]

#example("ldd 对比（实验三）")[
  #strong[题目]：实验三中 `ldd prog2c` 输出 `not a dynamic executable`，而 `ldd prog2r` 列出 `libc.so.6` 与 `ld-linux-x86-64.so.2`，却没有 `libvector.so`。解释两个输出差异的原因，并说明加载时链接与运行时 `dlopen` 的区别。
]

#method("静态链接 vs 动态链接 vs 运行时加载 对比")[
  #table(
    columns: (0.95fr, 1.5fr, 1.5fr, 1.35fr),
    align: (left, left, left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([特性], [静态库 `.a`], [加载时共享库 `.so`], [运行时 `dlopen`]),
    [链接时刻], [编译/链接时（compile time）], [程序加载时（load time）], [程序运行中（run time）],
    [库代码位置], [复制进可执行文件], [不复制，映射共享库], [按需加载，动态映射],
    [生成物命令], [`ar rcs` + `gcc -static`], [`gcc -shared -fpic` + `gcc`], [`gcc -shared -fpic` + `-ldl`],
    [更新库], [必须重新链接], [替换 `.so` 即可（ABI 兼容）], [替换 `.so` 即可],
    [内存占用], [每个进程各一份], [多进程共享同一份物理页], [多进程共享],
    [典型场景], [嵌入式/静态可执行], [libc、常规应用], [插件、按需加载、热更新],
  )
]

#extend("位置无关代码 PIC 与 GOT")[
  共享库被加载到哪个虚拟地址事先未知，所以其中的代码不能含绝对地址。`gcc -fPIC` 生成#hl[位置无关代码（Position-Independent Code）]：所有对全局数据的访问通过#hl[全局偏移表（GOT）]间接寻址，对函数的调用通过 PLT 跳转。加载时动态链接器把 .so 的虚拟基址定下来，填好 GOT 即可；这样同一份物理代码页可映射到多个进程的不同虚拟地址。第 9 章的“共享对象 mmap”正是它成立的基础。
]

== 7.6 库打桩（Library Interpositioning）

#defn("库打桩")[
  一种强大的链接技术，让程序员#hl[拦截对任意函数的调用]，在调用真正目标函数前后插入自己的代码。应用：安全（沙箱/限制）、加密、调试（Facebook 2014 用拦截 `write/writev/pwrite` 定位 iOS 应用里持续一年的文件损坏 bug）、监控与性能分析（统计调用次数、跟踪 malloc/free、检测内存泄漏）。按发生时刻分三种：编译时、链接时、加载/运行时。
]

#example("目标：不修改源码，跟踪 malloc/free 的地址与大小")[
  #strong[题目]：已知下列 `int.c` 只调用 `malloc(32)` 与 `free(p)`。要求不修改 `int.c` 的源码，在 `malloc/free` 调用前后打印分配大小与地址。分别说明编译时、链接时、运行时三种打桩各需提供什么文件或函数、关键命令/环境变量是什么，并指出哪种方式能拦截已编译好的第三方动态程序及库内部调用。

  ```c
  /* int.c */
  #include <stdio.h>
  #include <malloc.h>
  int main() {
      int *p = malloc(32);
      free(p);
      return 0;
  }
  ```
  期望输出类似：`malloc(32) = 0x...`、`free(0x...)`。
]

=== 方法 1：编译时打桩

#method("编译时：宏替换 + 自定义头文件")[
  + 写 `mymalloc.c`：定义 `void *mymalloc(size_t size) { void *ptr = malloc(size); printf(...); return ptr; }` 与 `myfree`（内部调用真正的 `malloc/free`）。
  + 写 `malloc.h`：
    ```c
    #define malloc(size) mymalloc(size)
    #define free(ptr)    myfree(ptr)
    void *mymalloc(size_t size);
    void myfree(void *ptr);
    ```
  + 编译：`gcc -Wall -DCOMPILETIME -c mymalloc.c`；链接：`gcc -Wall -I. -o intc int.c mymalloc.o`（`-I.` 让 `#include <malloc.h>` 优先找到当前目录的自定义头）。
  + 运行 `./intc` 即可打印。
  #key[局限]：只对“包含该头文件并重新编译”的源文件有效，拦截不了库内部或别处已编译代码里的调用。
]

=== 方法 2：链接时打桩

#method("链接时：`--wrap` 重定向符号")[
  + `mymalloc.c` 中定义 `__wrap_malloc`（内部调用 `__real_malloc`）与 `__wrap_free`，并声明 `void *__real_malloc(size_t); void __real_free(void *);`。
  + 链接选项 `-Wl,--wrap,malloc -Wl,--wrap,free` 告诉链接器：所有对 `malloc` 的#hl[未定义引用]解析到 `__wrap_malloc`；所有对 `__real_malloc` 的引用解析到真正的 `malloc`。
  + 命令：
    ```bash
    gcc -Wall -DLINKTIME -c mymalloc.c
    gcc -Wall -c int.c
    gcc -Wall -Wl,--wrap,malloc -Wl,--wrap,free -o intl int.o mymalloc.o
    ```
  + 特点：无需改源码/头文件，只影响参与本次链接的 `.o`；同样拦截不了共享库内部的调用。
]

=== 方法 3：加载/运行时打桩

#method("运行时：`LD_PRELOAD` + `dlsym(RTLD_NEXT)`")[
  + 在 `mymalloc.c` 中直接定义一个与库同名的 `malloc`（和 `free`），内部用 `dlsym(RTLD_NEXT, "malloc")` 获取“下一个”定义（即 libc 的真 `malloc`）再调用：
    ```c
    #define _GNU_SOURCE
    #include <stdio.h>
    #include <stdlib.h>
    #include <dlfcn.h>
    void *malloc(size_t size) {
        void *(*mallocp)(size_t size);
        char *error;
        mallocp = dlsym(RTLD_NEXT, "malloc");
        if ((error = dlerror()) != NULL) { fputs(error, stderr); exit(1); }
        char *ptr = mallocp(size);
        printf("malloc(%d) = %p\n", (int)size, ptr);
        return ptr;
    }
    /* free 同理：注意 if (!ptr) return; */
    ```
  + 编译成共享库并预加载：
    ```bash
    gcc -Wall -DRUNTIME -shared -fpic -o mymalloc.so mymalloc.c -ldl
    gcc -Wall -o intr int.c
    LD_PRELOAD="./mymalloc.so" ./intr
    ```
  + 动态链接器解析未定义引用（如 `malloc`）时，#hl[先在 `LD_PRELOAD` 指定的共享库中查找]，找到就用它；`RTLD_NEXT` 让包装函数还能找到被覆盖的 libc 版本。可拦截任意动态链接程序（包括 libc 内部调用），#key[但要注意递归：包装函数里不能再次调用被拦截的 `malloc`/`printf`（`printf` 可能调 `malloc`）等]。
]

#table(
  columns: (0.85fr, 1.45fr, 1.45fr, 1.4fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([方式], [关键机制], [典型命令/关键字], [拦截范围]),
  [编译时], [宏展开替换调用], [`#define malloc mymalloc`，`-I.`], [仅重新编译且包含头文件的源码],
  [链接时], [链接器符号重绑定], [`-Wl,--wrap,malloc`，`__wrap_`/`__real_`], [本次链接的所有 `.o` 外部引用],
  [运行时], [动态链接器搜索顺序], [`LD_PRELOAD`，`dlsym(RTLD_NEXT,...)`], [所有动态链接调用（含库内部）],
)

== 7.7 典型例题与易错点

#example("例题 1：符号解析综合判断")[
  #strong[题目]：两模块：`a.c` 有 `int x = 1; double y;` 与 `void f(){}`；`b.c` 有 `int x;` 与 `double y = 2.0;` 与 `void f(){}`。问链接结果。
  #strong[解]：`x`：强（`a.c` 的 `int x=1`）+ 弱（`b.c` 的 `int x`）$->$ 选 `a.c` 的已初始化 `x`；`y`：弱（`a.c` 的 `double y`）+ 强（`b.c` 的 `double y=2.0`）$->$ 选 `b.c` 的；`f`：两个强符号 $->$ #key[链接错误：multiple definition of `f`]。若把 `b.c` 的 `f` 改成 `static void f(){}`，则 `f` 变成局部符号，链接通过。
  #strong[易错]：`double y;` 是#hl[弱]符号不是未定义，它仍占 8 字节空间；强弱判断只看“有没有初始化”，不是看类型大小。
]

#example("例题 2：给出一串链接命令判断能否成功")[
  #strong[题目]：`main.o` 引用 `foo`（在 `liba.a` 的成员 `foo.o`，且 `foo.o` 引用 `bar`），`bar` 在 `libb.a` 的 `bar.o`（且 `bar.o` 引用 `baz`），`baz` 在 `liba.a` 的 `baz.o`（定义在 `main.o` 中也有一个弱定义 `int baz;` 不算）。
  问命令 `gcc main.o liba.a libb.a` 能否成功。
  #strong[解]：扫描 `main.o`：U=\{`foo`\}；`liba.a`：提取 `foo.o`，U=\{`bar`\}；`libb.a`：提取 `bar.o`，U=\{`baz`\}；扫描结束 U 非空 $->$ #key[失败 undefined reference to baz]。需要改为 `gcc main.o liba.a libb.a liba.a`（让 `liba.a` 再被扫描一次提取 `baz.o`）。
]

#example("例题 3：重定位值与机器码")[
  #strong[题目]：`.text` 起始 `0x401000`，`sum` 在 `0x401080`，重定位条目 `r.offset=0x1f`、`r.type=R_X86_64_PC32`、`r.addend=-4`。求写入值，并验证跳转。
  #strong[解]：`refaddr = 0x401000 + 0x1f = 0x40101f`；值 `0x401080 - 4 - 0x40101f = 0x5D`。该指令为 `call rel32`，长 5 字节、起始 `0x40101b`，下一条指令 `0x401020`，`0x401020 + 0x5D = 0x401080`，命中 `sum`。机器码小端序 `5d 00 00 00`。
]

#example("例题 4：打桩机制辨析")[
  #strong[题目]：问：要拦截一个已经编译好的第三方动态可执行程序里的 `malloc`，哪种打桩可行？为什么？
  #strong[解]：只能选#hl[加载/运行时打桩（`LD_PRELOAD`）]；编译时打桩需要重新编译源码、链接时打桩需要重新链接目标文件，都拿不到对方源码/目标文件。运行时打桩通过动态链接器搜索顺序把 `malloc` 解析到预加载 `.so`，且包装函数用 `dlsym(RTLD_NEXT,"malloc")` 转发给 libc。若想统计库内部对 `malloc` 的调用，也只有运行时打桩能覆盖。
]

#warn("第 7 章高频易错点")[
  + `.bss` #key[不占磁盘文件空间]（`NOBITS`），但运行时占内存并被清零；`.data` 才存初值。
  + `static` 局部变量：不在栈上，而在 `.data`/`.bss`，符号表里是#hl[局部符号]（`x.1`）；普通局部变量根本不进符号表。
  + `R_X86_64_PC32` 的 `addend` 是 `-4`，因为“PC 相对”是相对#hl[下一条指令]地址，而修补字段本身占 4 字节；算完一定用“下一条指令地址 + 值 = 目标地址”反验。
  + 弱符号 `double x;` 与强符号 `int x=7;` 同名时，`p2` 中按 `double` 写 `x` 会覆盖相邻变量——强弱规则不会帮你检查类型。
  + 静态库#key[必须放在命令行右侧]，否则“扫描时 U 还空着，库什么都不提取”。
  + `ar` 打包的 `.a` 是“带索引的 `.o` 集合”，`nm` 看的是每个成员的符号；`ldd` 看运行时动态依赖，静态链接的程序会显示 `not a dynamic executable`。
  + 编译时打桩是宏替换，链接时是 `--wrap` + `__real_`/`__wrap_`，运行时是 `LD_PRELOAD` + `dlsym(RTLD_NEXT)`——三者机制不要混淆。
]

#extend("链接与真实系统")[
  + #strong[加载器与运行时]：`execve`（第 8 章）读取 ELF 段头表，用 `mmap`（第 9 章）建立地址空间；动态链接器 `ld-linux.so` 本身也是一个共享对象。
  + #strong[安全与调试]：`LD_PRELOAD` 是内存检查工具（Valgrind 的部分、malloc 跟踪器、Jemalloc）的常用入口，也是恶意 rootkit/注入的入口；现代系统用 `AT_SECURE`/setuid 禁止 `LD_PRELOAD` 影响特权程序。
  + #strong[工程实践]：`-Wl,--start-group ... -Wl,--end-group` 可以处理静态库间的循环依赖；`-Wl,-rpath` 指定运行时共享库搜索路径；PIE + ASLR 让可执行文件也可位置无关，提高安全性。
  + #strong[与后续课程]：编译原理的符号表/重定位；操作系统的加载与动态链接；C++ 的 name mangling 与 `extern "C"` 都是为了链接器能解析唯一符号名。
]



== 易混对比与条件失效（速查卡）

#table(
  columns: (1.1fr, 1.75fr, 1.65fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([易混点], [正确结论], [条件失效会怎样]),
  [强弱符号], [强=函数/已初始化全局；弱=未初始化全局], [弱写成未初始化 `double` 覆盖相邻 `int` 不报警告；加 `-fno-common` 后多弱定义也报错],
  [`.data` vs `.bss`], [`.data` 存初值占文件；`.bss` 只记大小、加载清零], [以为 `.bss` 也存 0 字节文件内容，算错 ELF 文件大小/段 memsz 与 filesz 差值],
  [PC32 addend], [相对下一条指令，addend=$-4$], [忘加 $-4$ 或用指令起始算 `refaddr` $->$ 偏移差 4，call 跳到错误地址],
  [静态库顺序], [库在依赖者右边，循环依赖重复写], [`-lmine libtest.o`：扫描库时 U 为空，库不提取，报 undefined reference],
  [编译时 vs 运行时打桩], [宏只在源码层；`LD_PRELOAD` 覆盖动态链接所有调用], [拦截不了已编译第三方程序/libc 内部调用；或包装函数递归崩溃],
)

#chsend(
  [链接 = 符号解析 + 重定位。ELF 记 5 个关键节（`.text/.data/.bss/.symtab/.rel.*`）；强弱规则“强强错、强弱强、弱弱选”；PC32：`refaddr=节址+r.offset`，值 `S+A-refaddr`，下一条指令反验；静态库按命令行顺序按需提取，库放右边；共享库分加载时（`ld-linux.so`/`ldd` 可见）与运行时（`dlopen/dlsym`）；打桩三时机：宏 `-I.`、`--wrap/__real_`、`LD_PRELOAD`+`RTLD_NEXT`。],
  [符号表填写 7.2｜重定位计算 7.3｜静态库顺序 7.4｜共享库/打桩 7.5–7.6｜完整题见《作业精讲》第 7 章与《模拟卷》],
  [① `.bss` 占文件空间吗？② 写 `static int x=0;` 在哪个节、什么类型符号？③ 两模块都定义 `void f(){}` 会怎样？④ `r.offset=0x12`、`S=0x400560`、节址 `0x400500`、addend $-4$，填什么值？⑤ 拦截已编译程序 `malloc` 用哪种打桩？],
  [① 不占（NOBITS），运行时清零 ② `.data`（实际编译器可能放 `.bss`），局部符号 ③ 链接错误 multiple definition ④ `0x4A`，下一条指令 `0x400516+0x4A=0x400560` ⑤ 运行时 `LD_PRELOAD`+`dlsym(RTLD_NEXT)`],
)
