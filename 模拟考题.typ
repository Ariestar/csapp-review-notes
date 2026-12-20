#import "template.typ": *

#set document(title: "计算机系统导论（下）模拟考题与详解（CSAPP 第 7–12 章）", author: "wolllf (https://github.com/Ariestar)")

#set page(paper: "a4", margin: (x: 2cm, y: 2.2cm), numbering: "1")
#set text(font: ("Times New Roman", "SimSun"), size: 10.4pt, lang: "zh", region: "cn")
#set par(justify: true, leading: 0.78em, spacing: 1.0em)
#set heading(numbering: none)
#show heading.where(level: 1): it => block(above: 1.2em, below: 0.8em)[
  #line(length: 100%, stroke: 1.2pt + navy)
  #v(0.3em)
  #text(size: 18pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[#it.body]
]
#show heading.where(level: 2): set text(size: 12.8pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))
#show heading.where(level: 3): set text(size: 10.8pt, weight: "bold", fill: blue, font: ("Microsoft YaHei", "SimHei"))
#show raw: set text(font: ("Consolas", "Cascadia Mono", "SimSun"), size: 8.5pt)
#show raw.where(block: true): it => block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  fill: rgb("#F7F9FC"), stroke: (left: 2.5pt + blue),
  inset: (x: 0.7em, y: 0.4em), radius: (right: 2pt), [#it],
)
#set table(stroke: 0.4pt + rgb("#C9D3E0"), inset: 3.5pt)

#let qhead(n, score, body) = block(above: 0.8em, below: 0.4em)[
  #text(size: 11pt, weight: "bold", fill: navy)[第 #n 题（#score 分）]
  #h(0.6em)
  #body
]
#let answer(body) = block(
  width: 100%, breakable: true, above: 0.4em, below: 0.75em,
  fill: rgb("#F4F7FB"), stroke: (left: 3pt + blue), inset: (x: 0.9em, y: 0.5em), radius: (right: 3pt),
)[#text(weight: "bold", fill: blue)[解]#h(0.5em)#body]
#let drill(title, body) = block(
  width: 100%, breakable: true, above: 0.45em, below: 0.7em,
  fill: rgb("#F2F9F4"), stroke: (left: 3pt + green), inset: (x: 0.9em, y: 0.5em), radius: (right: 3pt),
)[#text(weight: "bold", fill: green, font: ("Microsoft YaHei", "SimHei"))[随堂练｜#title]#h(0.5em)#body]

#align(center)[
  #v(0.8cm)
  #text(size: 24pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[计算机系统导论（下）模拟考题与详解]
  #v(0.5em)
  #text(size: 12pt, fill: blue)[题型套路总结 · 10 道随堂练 · A / B 两卷（附答案与评分要点）]
  #v(0.4em)
  #text(size: 9.5pt, fill: rgb("#7A8699"))[wolllf · https://github.com/Ariestar]
]

= 题型套路总结（不限于本卷）

#block(fill: rgb("#F3F6FA"), stroke: (left: 3pt + navy), inset: 1em, radius: (right: 3pt))[
  #set par(first-line-indent: 0em)
  做题先判断三件事：#key[题目属于哪一章]、#key[核心对象是“符号/进程/地址/文件/连接/线程”中的哪一个]、#key[题目要的是“过程推演”还是“计算”还是“对比简答”]。
  下面按“题面信号 $->$ 对应模型 $->$ 固定步骤 $->$ 常见陷阱”整理；括号内是 A/B 卷或随堂练的对应题号，但套路适用于所有同类题。
]

== 一张总决策表

#table(
  columns: (1.6fr, 1.15fr, 2.1fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([题面信号], [对应模型/章节], [第一动作]),
  [“链接后报错 / 输出异常 / 多重定义 / 弱符号”], [ch7 符号解析], [标强/弱/局部/外部；套规则 1/2/3 与全局变量建议],
  [“给定 .text 地址、符号地址、重定位条目”], [ch7 重定位], [写 `refaddr = ADDR(s)+r.offset`，算 `S+A-refaddr`，用下一条指令反验],
  [“静态库命令行顺序 / 依赖图”], [ch7 静态库], [从左到右扫描，维护 U；库在被依赖目标之后；循环依赖重复库],
  [“共享库/ldd/dlopen/LD_PRELOAD”], [ch7 动态链接/打桩], [区分加载时、运行时、编译时打桩；`ldd` 看动态依赖],
  [“fork 后打印几次/什么顺序/进程图”], [ch8 进程控制], [画进程图，每个 fork 复制当前全部进程；标 `exit/return/wait`],
  [“waitpid 返回 / 退出状态 / 僵尸孤儿”], [ch8 进程回收], [查 `WIFEXITED/WEXITSTATUS`、`WIFSIGNALED/WTERMSIG`；判断谁等谁],
  [“缺页/除零/Ctrl-C/系统调用/异常分类”], [ch8 异常], [对号入座：中断/陷阱/故障/终止；返回 `I_next/I_current`/不返回],
  [“信号处理函数/未决/阻塞/SIGCHLD/计数”], [ch8 信号], [写 `pnb = pending & ~blocked`；查不排队、隐式阻塞、异步信号安全、竞争窗口],
  [“setjmp/longjmp / 超时 / 重启”], [ch8 非本地跳转], [首次返回 0 / `longjmp` 使返回 i；检查是否跳回活跃栈帧；`sigsetjmp(...,1)`],
  [“给 VA、页大小、TLB/页表/缓存参数”], [ch9 地址翻译], [补齐位数拆 VPN/VPO、TLBI/TLBT；查 TLB/PTE/缓存；拼 PA],
  [“页表为什么多级 / Core i7 / PTE 字段”], [ch9 多级页表], [算单级表大小；VPN 分段；PTE 权限位/有效位/脏位],
  [“mmap/fork/execve 的虚拟内存视角”], [ch9 内存映射], [文件映射/匿名映射；COW 标只读；fork 复制页表；execve 重建区域],
  [“malloc 请求算块大小/头部/对齐”], [ch9 分配器], [`asize = align_up(size+头+脚/指针, 对齐)`，至少最小块；头部 `asize|1`],
  [“找空闲块/分割/合并/碎片/利用率”], [ch9 分配器], [画块序列；首次/最佳适配；四种合并情况更新头脚；`Uk = max Pi / Hk`],
  [“显式/分离空闲链表/GC/内存 bug”], [ch9 进阶], [链表格式、LIFO vs 地址有序、大小类、标记-清除、七类 bug],
  [“open/read/write 返回/短读/RIO”], [ch10 Unix I/O], [检查返回值与 `EINTR`；RIO 三函数区别；异步信号安全],
  [“fd 编号/dup/dup2/fork 后读文件”], [ch10 三张表], [画 fd 表 $->$ 打开文件表 $->$ v-node；标共享打开文件项与偏移],
  [“stat 元数据 / 目录 / 标准 I/O 缓冲”], [ch10 元数据/stdio], [`st_mode` 宏；三张表；换行/fflush/exit 刷缓冲；stdio 不能用于信号/套接字],
  [“socket 调用顺序 / echo 服务器”], [ch11 套接字], [服务器 `socket->bind->listen->accept`；客户端 `socket->connect`；`fork` 后关 fd],
  [“HTTP 请求/响应 / 状态码 / chunked”], [ch11 HTTP], [请求行/响应行三字段；`\r\n` 空行；报头含义；1.0 vs 1.1],
  [“Tiny/CGI/动态内容 / 并发 httpserver”], [ch11 Web 服务器], [静态 `mmap`；动态 `fork+QUERY_STRING+dup2`；父子关闭 fd、SIGCHLD、SIGPIPE、403/404/501],
  [“三种并发服务器 / 迭代服务器阻塞”], [ch12 并发范式], [进程/事件/线程对比；backlog 只缓冲不服务；关闭 fd 与引用计数],
  [“共享变量/竞争/进度图/信号量”], [ch12 同步基础], [标共享变量类型与实例；`L/U/S` 临界区；P/V 保护；禁止区],
  [“生产者-消费者/读者-写者/预线程化”], [ch12 同步进阶], [信号量初值；先 P 资源再 P mutex；`readcnt` 首进末出；`sbuf` + `pthread_once`],
  [“线程安全/可重入/race/deadlock”], [ch12 进阶], [四类不安全函数；`_r` 版本/加锁复制；传参生命周期；锁顺序防死锁],
  [“psum/矩阵乘/加速比/Amdahl/一致性”], [ch12 TLP], [$S_p=T_1/T_p$、$E_p=S_p/p$、$T_k=p T/k+(1-p)T$；锁粒度、伪共享、内存带宽、顺序一致],
)

== 套路 1：链接——符号解析与重定位

#method("符号解析题四步")[
  + 给每个模块中的符号贴标签：强（函数/已初始化全局）、弱（未初始化全局）、局部（`static`）、外部（`extern` 或只有声明）。
  + 对每个同名符号套规则：强+强 $->$ 链接错误；强+弱 $->$ 选强；弱+弱 $->$ 任选/未知。
  + 注意类型：强弱类型不同时引用仍指向被选中的定义，但不同模块按各自声明的类型读/写会造成越界覆盖（如 `double` 覆盖相邻 `int`）。
  + 全局变量四条建议：能不用就不用；能用 `static` 就用；定义时初始化；引用外部变量用 `extern`。
]

#method("重定位计算五步")[
  + 读条目：`r.offset`（被修改字段在节内偏移）、`r.symbol`、`r.type`、`r.addend`。
  + `R_X86_64_PC32`：`refaddr = ADDR(s) + r.offset`；`*refptr = ADDR(symbol) + r.addend - refaddr`（addend 通常 $-4$）。
  + `R_X86_64_32`（绝对）：`*refptr = ADDR(symbol) + r.addend`（通常 addend 0）。
  + 转十六进制按小端写入操作数字段（`call rel32` 操作数占 4 字节）。
  + 反验：`下一条指令地址 + 补丁值 = 目标符号地址`（`call` 长 5 字节，下一条指令 = 指令起始 + 5）。
]

#method("静态库与共享库题判断")[
  + 静态库：`.a` 是带索引的 `.o` 集合；链接器按命令行顺序扫描，遇到 `.a` 时若 U 为空则不提取任何成员；库必须放在依赖它的 `.o` 之后；循环依赖重复写库或 `--start-group/--end-group`。
  + 共享库：`gcc -shared -fpic -o libx.so ...`；加载时链接由 `ld-linux.so` 完成，`ldd` 会列出；运行时 `dlopen/dlsym/dlclose`，`ldd` 不列出。
  + 打桩：编译时 = 宏替换 + `-I.`；链接时 = `-Wl,--wrap,malloc` + `__wrap_/__real_`；运行时 = `LD_PRELOAD` + `dlsym(RTLD_NEXT,...)`。
]

== 套路 2：ECF——fork / 进程图 / waitpid / execve

#method("fork 输出题四步")[
  + 从 main 开始，每遇到一个 `fork()`，当前#hl[所有存活进程]都各自分裂成父、子两份（父分支走 `fork()!=0`，子分支走 `fork()==0`）。
  + 标每个进程的 `printf` 次数与内容；注意 `exit` 终止当前进程（不返回上层），`return` 返回上层继续执行。
  + 画进程图：每进程一条链，边表示 happens-before；`waitpid` 让父进程在子进程退出后才继续。
  + 统计总行数 = 各进程打印次数之和；可行输出 = 进程图的所有拓扑排序（不要求整齐，但不能违反边方向）。
]

#method("waitpid 状态与 execve")[
  + `wait(&status)` 回收任一子进程；`waitpid(pid,&status,options)` 指定；`WNOHANG` 不阻塞（无终止子进程返回 0）；`options=0` 阻塞。
  + 正常退出：`WIFEXITED(status)` 为真，退出码 `WEXITSTATUS(status)`；被信号终止：`WIFSIGNALED(status)` 为真，信号号 `WTERMSIG(status)`。
  + `execve(path, argv, envp)`：覆盖代码/数据/堆/栈；保留 PID、fd、信号上下文；成功不返回；`argv[0]=filename`，`argv[argc]=NULL`、`envp[n]=NULL`；`environ` 指向 `envp`。
]

== 套路 3：信号——pending/blocked、安全 handler、竞争

#method("信号题六问")[
  + 谁发、发给谁（进程/进程组）、什么信号、默认动作还是被捕获？
  + 同类型是否已 pending（信号不排队）？是否被 blocked？处理期间同类型被隐式阻塞。
  + handler 是否只调用异步信号安全函数（`write`/`_exit`，不 `printf/malloc/exit`）？是否保存恢复 `errno`？共享标志是否 `volatile sig_atomic_t`？
  + 是否在 handler 中循环 `waitpid(-1,NULL,WNOHANG)` 回收所有子进程？
  + 竞争窗口：`fork` 到 `addjob`（用 `sigprocmask` 阻塞 `SIGCHLD`）；`while(!flag) pause()`（用 `sigsuspend` 原子解除阻塞并睡眠）。
  + 超时：`alarm(sec)` + `SIGALRM` handler + `siglongjmp` 回到 `sigsetjmp` 保存点；`sigsetjmp(buf,1)` 恢复信号掩码。
]

== 套路 4：虚拟内存——地址翻译八步

#method("拿到 VA 就照做")[
  + 写 $N=2^n, M=2^m, P=2^p$；VA 补足 $n$ 位，拆 VPN（高 $n-p$ 位）与 VPO（低 $p$ 位）。
  + VPN 拆 TLBI（低 $t$ 位，$2^t$ 组）与 TLBT（其余高位）。
  + 查 TLB 组：比较 Valid 与 tag $->$ 命中取 PPN；未命中查页表 PTE[VPN]。
  + PTE Valid=0 $->$ 缺页（PPN 写 “-”，后续留空）；Valid=1 $->$ 取 PPN。
  + 拼 PA = PPN 左移 $p$ 位 | VPO（=PPO）。
  + 拆 PA：CT（高 $m-b-c$ 位）、CI（中间 $c$ 位，$2^c$ 行）、CO（低 $b$ 位，$2^b$ 字节/块）。
  + 查缓存 CI 行：Valid=1 且 tag==CT $->$ 命中，取 CO 处字节；否则未命中（读内存）。
  + 记录：TLB 命中？缺页？缓存命中？字节/“-”/“Mem”；每步写清十六进制与二进制。
]

== 套路 5：malloc——块计算、合并与分配器行为

#method("块大小/头部/合并速算")[
  + 请求 `size`：`asize = align_up(size + 头部开销, 对齐)`，且 大于等于 最小块；隐式链表已分配块只有 4/8 字节头，空闲块还要加脚部；显式链表空闲块再加两个指针；64 位下指针 8B。
  + 头部值（隐式/显式）：`PACK(asize, alloc) = asize | alloc`（已分配最低位 1，空闲 0）；空闲块头脚同值。
  + 释放合并：`prev_alloc = GET_ALLOC(FTRP(PREV_BLKP(bp)))`；`next_alloc = GET_ALLOC(HDRP(NEXT_BLKP(bp)))`；四种情况（前/后分配）分别更新当前块或前块的头和脚；情况 3/4 返回#hl[前块]指针。
  + 利用率：聚合负载 $P_k$、堆大小 $H_k$、$U_k=(max_(i<=k)P_i)/H_k$；内部碎片 = 块大小 $-$ 有效负载（分配时可知）；外部碎片 = 空闲总量够但无单个够大块（依赖未来）。
]

== 套路 6：系统级 I/O——三张表与偏移

#method("fd 题三步")[
  + 画三张表：进程 fd 表（0/1/2…）$->$ 打开文件表项（文件位置 file pos、引用计数 refcnt、flags）$->$ v-node（文件元数据）。
  + 标共享关系：两次 `open` = 两个打开文件表项（独立偏移）；`fork` = 父子共享打开文件表项（偏移共享，refcnt+1）；`dup/dup2` = 同一打开文件表项（共享偏移，refcnt+1）；`close` 使 refcnt-1，归零才释放。
  + 跟踪读写：`read/write` 从共享打开文件项的当前偏移开始并推进它；`O_APPEND` 每次写前移动到文件末尾；`dup2(old,new)` 先关闭 new 再复制。
}

== 套路 7：网络——socket 流程与 HTTP 报文

#method("socket 与 HTTP 模板")[
  + 服务器：`getaddrinfo(``NULL, port, AI_PASSIVE|...)` $->$ `socket(AF_INET, SOCK_STREAM, 0)` $->$ `bind` $->$ `listen` $->$ 循环 `accept`（每次重置 `clientlen`）$->$ 读写 `connfd` $->$ `close(connfd)`。
  + 客户端：`getaddrinfo(host, port, ...)` $->$ `socket` $->$ `connect` $->$ 读写 `clientfd` $->$ `close`。
  + 并发（fork）：`accept` 后 `if (Fork()==0){ Close(listenfd); echo(connfd); Close(connfd); exit(0); }`，父进程立刻 `Close(connfd)`；`SIGCHLD` 循环 `waitpid(-1,NULL,WNOHANG)` 回收。
  + HTTP：请求行 `<method> <uri> <version>` + 报头 + 空行（`\r\n\r\n`）；响应行 `<version> <code> <msg>` + 报头 + 空行 + 正文；200/301/403/404/501；HTTP/1.1 持久连接、`Host` 必须、`chunked` 十六进制块长 + `0` 结束。
  + Tiny/CGI：静态 `serve_static`（`mmap` 文件 $->$ `Rio_writen`）；动态：URI 含 `cgi-bin` $->$ `fork` $->$ `setenv("QUERY_STRING", cgiargs, 1)` $->$ `Dup2(fd, STDOUT_FILENO)` $->$ `execve`；`Content-length/Content-type` 由 CGI 子进程输出。
]

== 套路 8：并发——竞争、信号量、死锁、线程安全

#method("同步题五步")[
  + 找共享变量（全局/static/被指针指向的栈）与所有线程对它的读写；标出临界区（访问共享变量的完整区间）。
  + 选工具：互斥用 `sem_t mutex`（初值 1）；资源计数用 `slots=n, items=0`；条件等待用 `sigsuspend`/条件变量；一次性初始化用 `pthread_once`。
  + 套模板：`P(mutex)` 包住临界区，`V(mutex)` 释放；生产者-消费者必须#key[先 P 资源信号量再 P mutex]；读写者用 `readcnt` 首进 `P(w)`、末出 `V(w)`。
  + 检查死锁：画等待图或列出每个线程阻塞时持有的锁；若存在环 $->$ 死锁；所有线程按同一锁顺序获取可避免。
  + 线程安全/可重入：四类原因（共享变量未保护 / 跨调用状态 / 返回静态变量指针 / 调用不安全函数）；`rand_r`、lock-and-copy、`_r` 版本。
]

== 套路 9：并行性能与内存一致性

#method("公式与三条结论")[
  + 加速比 $S_p = T_1/T_p$；效率 $E_p = S_p/p$；绝对加速比分母用串行版本时间，相对加速比分母用并行版本 1 核时间。
  + Amdahl：$T_k = p T/k + (1-p)T$；$T_oo=(1-p)T$；最大加速比 $1/(1-p)$；串行部分 $1-p$ 越大，上限越低。
  + 三条结论：锁竞争使并行更慢（psum-mutex）；每元素内存访问仍慢（psum-array）；寄存器累加 + 最后写一次最快（psum-local）；线程数超过核数后受内存带宽与调度限制，效率下降；不同线程写同一缓存行会伪共享，用 64 字节对齐消除。
  + 顺序一致性：每个线程内部程序序保持，线程间任意交错；若某输出要求因果环则不可能；实际硬件靠缓存一致性协议（snoopy：Invalid/Shared/Exclusive）保证一致视图。
]

#note("最后 60 秒检查清单")[
  ① 重定位反验了吗？② 强弱符号/静态库顺序标了吗？③ fork 的 exit vs return 分清了吗？④ 信号排队/阻塞/handler 安全提到了吗？⑤ VPN/VPO、PPN/PPO、TLBI/TLBT 位数对吗？⑥ 块大小加头/脚再对齐了吗？合并更新头脚了吗？⑦ fd 三表与偏移共享画了吗？⑧ HTTP 空行、`Host`、状态码写了吗？⑨ fork 并发服务器父子关闭 fd 了吗？⑩ 信号量初值与 P 顺序、锁顺序、死锁检查了吗？⑪ 加速比/效率/Amdahl 公式与单位（%）对吗？
]

= 随堂练（10 题及详解）

#drill("练 1｜重定位计算")[
  `.text` 起始地址 `0x401100`，符号 `foo` 位于 `0x401180`。某 `call` 指令在 `.text` 偏移 `0x21` 处，重定位条目 `r.offset=0x22`、`r.type=R_X86_64_PC32`、`r.addend=-4`。求应写入的值，并写出反验等式。
]
#answer[
  `refaddr = 0x401100 + 0x22 = 0x401122`；值 `0x401180 - 4 - 0x401122 = 0x5A`。`call` 指令起始 `0x401121`（偏移 0x21），长 5 字节，下一条指令地址 `0x401126`；`0x401126 + 0x5A = 0x401180`，命中 `foo`。机器码小端为 `5a 00 00 00`。#key[评分点]：refaddr 对（2 分）；公式与结果（2 分）；反验等式（1 分）。
]

#drill("练 2｜符号解析与静态库顺序")[
  A：`a.c` 有 `int count = 0; int total;` 与 `void init(){}`；`b.c` 有 `int count = 1;` 与 `void init(){}`。链接会怎样？\
  B：`main.o` 引用 `foo`（`libx.a` 的成员，且该成员引用 `bar`），`bar` 在 `liby.a` 的成员（该成员引用 `baz`），`baz` 定义在 `libx.a` 的另一成员。给出最少命令行。
]
#answer[
  A：`count` 两个都是#hl[强符号]（已初始化全局）$->$ 规则 1 #key[链接错误 multiple definition]；`init` 也是两个强符号 $->$ 同样报错。`total` 是弱符号但不冲突。修复：其中一个 `static` 或只保留一个定义。\
  B：`gcc main.o libx.a liby.a libx.a`。扫 main.o（U=foo）；libx.a 提取 foo 成员（U=bar）；liby.a 提取成员（U=baz）；再次扫 libx.a 提取 baz 成员消去 U。若只写前两个库，结束时 U 非空报 undefined reference to `baz`。
]

#drill("练 3｜fork 与进程图")[
  ```c
  int main() {
      printf("A\n");
      if (Fork() == 0) {
          printf("B\n");
          Fork();
          printf("C\n");
          exit(0);
      }
      printf("D\n");
      Wait(NULL);
      printf("E\n");
      exit(0);
  }
  ```
  问：(1) 共输出多少行；(2) 给出一种可行输出与一种不可行输出并说明理由。
]
#answer[
  (1) 主进程打印 `A`（fork 前仅一次）与 `D`；第一次 fork 的子进程打印 `B`，再 fork 出孙进程；子进程与孙进程各打印一次 `C` 后 `exit(0)`（子进程不会执行父分支的 `D/Wait/E`，因为 `if` 块内 `exit` 终止）。主进程 `D` 后 `Wait` 等子进程终止（子进程要等其孙进程？子进程 `exit(0)` 前不 wait，所以子进程可能在孙进程打印 `C` 前就退出；但子进程已 `printf` 了 `B` 与自己的 `C`）。计数：`A`×1、`B`×1、`C`×2、`D`×1、`E`×1，共 #hl[6 行]。\
  (2) 可行：`A B C D C E`（父子交错；子进程打印 B、C 后退出，孙进程再打印 C；父进程 D 后 wait 到子进程退出再 E；孙进程可能晚于子进程被收养但仍打印 C，所以 `E` 不一定要等孙进程）。严格偏序：`A` 最先；`B < C_子 < exit_子`；`D < Wait < E`；`Wait` 只需等其直接子进程（不是孙进程），所以 `E` 可在孙进程的 `C` 前或后。不可行示例：`B A D E C C`（A 必须在最前）、`A D E B C C` 其实可行（子进程还没运行，父 wait 阻塞到子退出 thì E 可在孙 C 前？父 wait 返回需子进程退出；子进程退出前已打印 B/C，故 E 必在 B 与子进程的 C 之后！所以 `A D E B C C` 不可行）。答案可写：`E` 必须在 `B` 与子进程的 `C` 之后（因为 wait 等子进程终止）；孙进程的 C 可滞后。
]
#note("点评")[`Fork()` 只在 `if` 条件里执行一次；`exit(0)` 在子分支里结束整个子进程，不会回到父分支。判断偏序时区分“直接子进程”与“孙进程”：`Wait` 只等直接子进程。]

#drill("练 4｜信号：不排队与 handler 安全")[
  某程序注册了 `SIGUSR1` 处理函数（内部 `sleep(1)` 后 `counter++`），子进程在短时间内连续向父进程发送 10 次 `SIGUSR1`。问父进程最后 `counter` 大致是多少？为什么？若要在处理函数中安全打印 `"got\n"`，应该调用什么函数而不是 `printf`？handler 入口/出口还要做什么？
]
#answer[
  `counter` 大约为 #hl[2]（第一次信号进入 handler 期间，同类型信号被#hl[隐式阻塞]；后续 9 次最多把 pending 位置 1，其余被#key[丢弃]，因为#key[信号不排队]；第一次 handler 返回后 pending 仍为 1，再执行一次 handler，共 2 次）。不能靠信号计数事件。\
  安全输出用 `write(STDOUT_FILENO, "got\n", 4)` 或 CS:APP 的 `Sio_puts`（异步信号安全）；不要用 `printf`（非异步信号安全）。handler 入口保存 `int olderrno = errno;`，出口 `errno = olderrno;`；共享标志用 `volatile sig_atomic_t`；访问共享结构时临时阻塞所有信号。
]

#drill("练 5｜地址翻译计算（自包含小系统）")[
  系统：16 位虚拟地址、14 位物理地址、页大小 256B（$p=8$）；TLB 4 组 2 路（TLBI 2 位、TLBT 6 位）；L1 缓存 16 行、每块 16B、直接映射、物理寻址。已知：
  - TLB 组 2 中有一项 Valid=1、Tag=`0x04`、PPN=`0x2A`；
  - 缓存行 3 有 Valid=1、Tag=`0x2A`，该行前 4 字节为 `10 20 30 40`（小端）。
  求 VA = `0x1234` 的 VPN、VPO、TLBI、TLBT、是否 TLB 命中、PPN、PA、CO、CI、CT、是否缓存命中、读到的字节。
]
#answer[
  `0x1234` = `0001 0010 0011 0100`：VPO = 低 8 位 = `0x34`；VPN = 高 8 位 = `0x12`。\
  TLBI = VPN 低 2 位 = `0x12 & 3 = 2`；TLBT = VPN 高 6 位 = `0x12 >> 2 = 0x04`。\
  TLB 组 2 有 Valid=1、Tag=`0x04` 的项 $->$ #hl[TLB 命中]，PPN=`0x2A`，无缺页。\
  PA = `0x2A << 8 | 0x34 = 0x2A34`（14 位：`10 1010 0011 0100`）。\
  缓存：块 16B $->$ CO 4 位；16 行 $->$ CI 4 位；CT = 14$-$4$-$4 = 6 位。`0x2A34`：CO = 低 4 位 = `4`；CI = `(0x2A34 >> 4) & 0xF = 0x2A3 & 0xF = 3`；CT = `0x2A34 >> 8 = 0x2A`。\
  行 3 Valid=1、Tag=`0x2A` $->$ #hl[缓存命中]。块内偏移 CO=4 处字节：前 4 字节 `10 20 30 40` 对应偏移 0..3，偏移 4 是下一字节（题目未给出，设为 `X`；若问偏移 0 则读 `0x10`，偏移 1 读 `0x20`，依此类推——取字节看 CO）。#key[注意]：本题 CO=4 读第 5 个字节；若按 4 字节块（CO 2 位）则 CO=0 读 `0x10`。考试按题目块大小算准 CO。
]

#drill("练 6｜隐式链表：块大小、首次适配与合并")[
  4 字节头部、8 字节对齐、隐式空闲链表带脚部（空闲块有脚，已分配块无脚）。堆初始：`[8/1][16/0][8/1][0/1]`（数字为字节大小/分配位，`0/1` 为结尾块）。依次执行：`p = malloc(3)`；`q = malloc(10)`；`free(p)`。问每个请求后的块布局与是否发生合并；`malloc(3)` 请求的块大小怎么算？
]
#answer[
  `malloc(3)`：$3+4=7 ->$ 对齐到 8（最小块 8/16），块大小 8、头部 `0x9`。首次适配扫描：第一块 `8/1` 已分配，第二块 `16/0` 空闲且够大 $->$ 分配。`16/0` 若剩余 $16-8=8 \>= $ 最小块 8/16？若最小块 16 则不分割整块分配（内部碎片 16 负载），若按 8 最小可分割成 `8/1` + `8/0`。按常见 64 位最小块 16：`16/0` 整块分配（变为 `16/1`，去脚部），布局 `[8/1][16/1][8/1][0/1]`。`q=malloc(10)`：$10+4=14 -> 16$，剩余块只有 `8/1` 不可用 $->$ 需 `sbrk` 扩展堆（新空闲块）。`free(p)`：p 是第一个块 `8/1`，前块是序言块已分配、后块 `16/1` 已分配 $->$ 情况 1，标记为 `8/0`，不与任何块合并。#key[评分点]：块大小/对齐；首次适配选第二块；分割阈值；合并四种情况判断。]
]

#drill("练 7｜dup2 / dup / fork 与文件偏移")[
  文件 `f` 内容为 `ABCDEFGH`。程序：`fd1=open("f",O_RDONLY); fd2=open("f",O_RDONLY); dup2(fd1,fd2); read(fd1,&c1,1); read(fd2,&c2,1);` 然后 `fork()`；子进程 `read(fd1,&c3,1);` 父进程 `wait` 后 `read(fd2,&c4,1);`。问 `c1,c2,c3,c4` 分别是什么？说明 `dup2` 和 `fork` 各共享了什么。
]
#answer[
  两次 `open` 得到两个独立打开文件表项（各自偏移 0）；`dup2(fd1, fd2)` 把 fd2 表项替换为 fd1 的打开文件表项，此后 fd1/fd2 共享同一打开文件项、共享偏移。`read(fd1)` 从偏移 0 读 `'A'`，偏移变 1；`read(fd2)` 从共享偏移 1 读 `'B'`，偏移变 2。`fork` 后父子共享 fd1/fd2 指向的打开文件表项（偏移共享，refcnt 增加）；子进程先读偏移 2 得 `'C'`（偏移变 3），父进程 `wait` 后读偏移 3 得 `'D'`。所以 `c1='A', c2='B', c3='C', c4='D'`。#key[dup2] 共享打开文件项；#key[fork] 共享父进程的打开文件表项（文件偏移共享），不是复制文件内容。
]

#drill("练 8｜socket 服务器补全与 HTTP 状态码")[
  补全下面的并发 echo 服务器关键语句，并说明 `SIGPIPE`:\
  `connfd = Accept(listenfd, (SA *)&clientaddr, &clientlen); if (Fork() == 0) { （1）; echo(connfd); （2）; exit(0); } （3）;`\
  另外：请求 `POST /x HTTP/1.0`、请求 `GET /missing.html HTTP/1.0`、请求 `GET /../etc/passwd HTTP/1.0` 在实验 httpserver 中分别返回什么状态码？
]
#answer[
  (1) `Close(listenfd)`（子进程关监听套接字）；(2) `Close(connfd)`（子进程关连接）；(3) `Close(connfd)`（父进程关已连接描述符，重要，否则引用计数不归零、连接不释放、fd 泄漏）。`SIGPIPE`：客户端提前断开后子进程写套接字会收到 `SIGPIPE`（默认终止进程），服务器应 `signal(SIGPIPE, SIG_IGN)` 忽略或处理，写操作返回 `EPIPE`，子进程正常退出。\
  状态码：POST 非 GET $->$ `501 Not Implemented`；文件不存在 $->$ `404 Not found`；URI 含 `..` 目录穿越 $->$ `403 Forbidden`。
]

#drill("练 9｜生产者-消费者与读者-写者")[
  4 槽共享缓冲 `sbuf`：`sbuf_init(&sp, 4)` 后 `mutex/slots/items` 初值各是多少？若某时刻 `slots=0, items=4`，写出一个生产者 `sbuf_insert` 与一个消费者 `sbuf_remove` 交错执行的过程；若把 `sbuf_insert` 中两个 P 改为 `P(&mutex); P(&slots);` 会发生什么？\
  第一类读者-写者中 `readcnt` 初值？第一个读者和最后一个读者分别做什么 P/V？为什么写者可能饥饿？
]
#answer[
  初值：`mutex=1, slots=4, items=0`。当 `slots=0`（满）时生产者 `P(&slots)` 阻塞（不持 mutex）；消费者 `P(&items)` 成功（items 变 3），`P(&mutex)` 成功（1 $->$ 0），取走一个后 `V(&mutex)`（回 1）、`V(&slots)`（0 $->$ 1 唤醒生产者）；生产者被唤醒，完成 `P(&slots)`（1 $->$ 0），再 `P(&mutex)` 插入。 若先 `P(&mutex)` 再 `P(&slots)`：满时生产者持有 mutex 阻塞在 slots，消费者要消费必须先拿 mutex $->$ #key[死锁]。 第一类读者-写者：`readcnt=0`；第一个读者（`readcnt==1`）执行 `P(&w)` 阻止写者，最后一个读者（`readcnt==0`）执行 `V(&w)` 释放；写者直接 `P(&w)`。饥饿：等待的写者与新到读者可能在 `w` 队列里，`V(w)` 可能唤醒读者；读者源源不断时写者永远等不到。
]

#drill("练 10｜死锁与加速比")[
  (1) 线程 A：`P(m1); P(m2); ...; V(m1); V(m2)`；线程 B：`P(m2); P(m1); ...; V(m2); V(m1)`。说明死锁如何发生，并给出修改方案。\
  (2) 4 核机器上某程序串行部分占 25%，可并行部分占 75%。按 Amdahl 定律，4 核时理论加速比与极限加速比是多少？若实测 4 核运行时间是 1 核的 1/2.8，效率是多少？
]
#answer[
  (1) 若 A 拿到 `m1`、B 拿到 `m2`，A 等 `m2`（B 持有），B 等 `m1`（A 持有）$->$ 循环等待，永久阻塞。修复：#hl[统一加锁顺序]，两个线程都先 `P(m1)` 再 `P(m2)`（释放顺序任意）。\
  (2) $T_k = p T/k + (1-p)T$，$p=0.75,k=4$：加速比 $T/T_4 = 1 / (0.75/4 + 0.25) = 1 / (0.1875 + 0.25) = 1/0.4375 approx 2.29$；极限 $k -> oo$ 时 $T_oo = 0.25 T$，极限加速比 $1/0.25 = 4$。实测 $S_4 = 2.8$，$E_4 = S_4/4 = 70%$（若 $T_1$ 为串行时间，(2.8/4)=70%）。
]

= A 卷（基础，100 分）

#qhead(1, 20)[#strong[概念填空/选择（每题 2 分，共 10 小题）]]
+ 目标文件 `.bss` 节是否占用磁盘文件空间？（　　）。\
+ 链接器中，未初始化的全局变量是（　　）符号。\
+ `fork()` 调用一次返回（　　）次；`execve()` 调用一次（成功时）（　　）返回。\
+ 故障（fault）处理后通常重新执行（　　）指令。\
+ 进程的打开文件描述符表是每个（　　）一份；打开文件表是（　　）共享的。\
+ 虚拟地址中页内偏移 VPO 与物理地址的（　　）相等。\
+ HTTP 响应中，报头结束的标志是（　　）。\
+ 线程默认处于（　　）（joinable/detached）状态。\
+ 信号量不变量是 $s >=$ （　　）。\
+ Amdahl 定律中，若可并行比例 $p=0.8$，无论多少核，最大加速比不超过（　　）。

#qhead(2, 10)[#strong[链接与重定位]]
两模块：`m1.c` 定义 `int x = 5; int y; void f(){}`；`m2.c` 定义 `double x; void f(){}`。\
(1) 说明链接器对 `x` 与 `f` 的处理结果（链接成功/报错）。\
(2) `.text` 起始 `0x400500`，`sum` 位于 `0x400560`，`main.o` 中 `call sum` 的重定位条目为 `r.offset=0x12, R_X86_64_PC32, addend=-4`。求写入值并反验。

#qhead(3, 12)[#strong[异常控制流]]
```c
int main() {
    pid_t pid = Fork();
    if (pid == 0) {
        printf("C1\n");
        Fork();
        printf("C2\n");
        exit(0);
    }
    printf("P1\n");
    Wait(NULL);
    printf("P2\n");
    exit(0);
}
```
(1) 共打印多少行？分别统计各字符串次数。\
(2) 给出一组可行输出与一组不可行输出，说明理由。\
(3) 若子进程 `exit(3)`、被 `Wait(NULL)` 回收，父进程如何取得退出码 3？写出宏。

#qhead(4, 8)[#strong[信号]]
(1) 简述信号未决（pending）与阻塞（blocked）的区别，为什么信号不能用于计数。\
(2) 写出 `SIGCHLD` 处理函数中避免僵尸且不阻塞的正确写法（含 `errno` 保护）；说明 `sigprocmask` 在 `fork` 前后消除 `addjob` 竞争的用法。\
(3) 为什么 `while(!flag) pause();` 有竞争？正确替代是什么？

#qhead(5, 14)[#strong[虚拟内存地址翻译]]
14 位虚拟地址、12 位物理地址、页大小 64B；TLB 4 组 4 路；缓存 16 行、每块 4B、直接映射、物理寻址。给定 VA = `0x03D4`，TLB 组 3 中 tag `0x03` 有效且 PPN=`0x0D`；缓存第 5 行有效、tag `0x0D`，偏移 0 字节为 `0x36`。\
(1) 求 VPN、VPO、TLBI、TLBT；(2) TLB 命中？缺页？PPN？(3) 求 PA 及 CO、CI、CT；(4) 缓存命中？读到什么？(5) 说明 `fork` 后写时复制（COW）的流程。

#qhead(6, 12)[#strong[动态内存分配]]
(1) 4 字节头、8 字节双字对齐、隐式链表已分配块无脚部；求 `malloc(6)`、`malloc(13)`、`malloc(24)` 的块大小与头部值（十六进制）。\
(2) 块布局 `[16/1][16/0][16/1][0/1]`，释放中间的 `16/1`？不，释放第二块后的已分配块（即原第三块 `16/1`），写出合并后的布局（说明情况与头脚更新）。\
(3) 某分配器前 3 次请求后聚合负载分别为 8、16、24 字节，堆大小增长到 32 字节；求 $U_2$（第 3 个请求后峰值利用率）。若之后释放到聚合负载 8 字节而堆仍 32 字节，$U_k$ 是否变化？

#qhead(7, 8)[#strong[系统级 I/O]]
程序打开文件 `f`（内容 `abcdef`）：`fd1 = open("f", O_RDONLY); fd2 = open("f", O_RDONLY); fd3 = dup(fd1); Read(fd1,&c1,1); Read(fd2,&c2,1); Read(fd3,&c3,1);`\
(1) `c1, c2, c3` 各是什么？`fd1/fd2/fd3` 哪些共享打开文件表项？\
(2) 若程序改为只 `fd1 = open("f", O_RDONLY)` 后立即 `fork`：子进程从 fd1 读 2 字节、父进程 `wait` 后从 fd1 读 2 字节，各自读到什么？\
(3) shell 如何用 `open/dup2/close` 实现 `ls > out.txt`？

#qhead(8, 6)[#strong[网络与 HTTP]]
(1) 写出服务器端 socket 调用顺序（含 `getaddrinfo`）；监听描述符与已连接描述符有什么区别？\
(2) 给出 HTTP 请求行与响应行的格式；状态码 200、301、404、501 的含义。\
(3) Tiny 中 `GET /cgi-bin/adder?3&4 HTTP/1.0` 的 `QUERY_STRING` 是什么？谁负责输出 `Content-length` 与 `Content-type`？

#qhead(9, 6)[#strong[并发与信号量]]
```c
volatile long cnt = 0; sem_t mutex;   /* Sem_init(&mutex, 0, 1); */
void *worker(void *p) {
    for (int i = 0; i < 1000; i++) { P(&mutex); cnt++; V(&mutex); }
    return NULL;
}
```
(1) 若去掉 `P/V`，为什么 `cnt` 可能小于 2000？从 `cnt++` 的 L/U/S 三步解释。\
(2) 用两个线程执行带锁版本，最终 `cnt` 是多少？锁为什么保证正确（进度图角度）？\
(3) 解释生产者-消费者中 `slots/items` 初值及“先 P 资源信号量再 P mutex”的原因。

#qhead(10, 4)[#strong[综合简答]]
(1) 列举进程并发与线程并发各自的优缺点（各两条）。\
(2) 线程不安全的四类原因是什么？各举一例及修复方法。

== A 卷答案与评分要点

#answer[
  #strong[1.]（每题 2 分）① 不占（只占节头，运行时清零） ② 弱 ③ 两；永不 ④ 引起故障的当前（`I_current`） ⑤ 进程；所有进程 ⑥ PPO（物理页偏移） ⑦ 空行 `\r\n` ⑧ joinable ⑨ 0 ⑩ 5（$1/(1-0.8)$）。
]
#answer[
  #strong[2.]（10 分）(1) `x`：`m1.c` 的 `int x=5` 是强符号，`m2.c` 的 `double x` 是弱符号，按规则 2 选强符号 `int x=5`（4 分）；`f`：两个模块都定义 `void f()`，都是强符号，按规则 1 #key[链接错误 multiple definition of f]（3 分）。\
  (2) `refaddr = 0x400500 + 0x12 = 0x400512`（1 分）；值 `0x400560 - 4 - 0x400512 = 0x4A`（1 分）；`call` 在偏移 0x11（操作数在 0x12，长 5 字节），下一条指令 `0x400500+0x16 = 0x400516`；`0x400516 + 0x4A = 0x400560`（1 分）。
]
#answer[
  #strong[3.]（12 分）(1) 初始父进程 P 调用 `Fork()` 产生子进程 C；C 进入 `if`：打印 `C1`，再 `Fork()` 产生孙进程 G，然后 C 与 G 各打印一次 `C2` 并 `exit(0)`；P 跳过 `if`，打印 `P1`，`Wait(NULL)` 等待其直接子进程 C 结束（不等孙进程 G），然后打印 `P2`。计数：`C1`=1、`C2`=2、`P1`=1、`P2`=1，共 #hl[5 行]（6 分）。\
  (2) 可行：`C1 C2 P1 C2 P2`（子进程打印 C1、fork 孙，孙或子打印 C2 任意，父 P1，wait 后 P2）；不可行：`P2 P1 C1 ...`（P1 在 P2 前且 Wait 在 P2 前；C1 必须在 P1 前? 不要求父子顺序，但 P2 必须在 Wait 返回后、即第一个子进程退出后）。评分：可行输出 2 分，不可行理由 2 分。\
  (3) `if (WIFEXITED(status)) printf("%d\n", WEXITSTATUS(status));` 输出 3（2 分）。
]
#answer[
  #strong[4.]（8 分）(1) pending：已发送未接收的信号集合（位向量，发送置位、接收清零）；blocked：阻塞掩码，阻塞的信号不接收直到解除。每种信号只有一个 pending 位，#key[不排队]，多次同类型信号会被合并，不能计数（2 分）。\
  (2) `void handler(int sig){ int old=errno; pid_t p; while((p=waitpid(-1,NULL,WNOHANG))>0); errno=old; }`（循环回收+保护 errno，2 分）；`fork` 前 `sigprocmask(SIG_BLOCK,&mask_one,&prev)` 阻塞 `SIGCHLD`，子进程在 `execve` 前恢复原掩码，父进程 `addjob` 后恢复，避免子进程先结束导致 handler 先 deletejob 的竞争（2 分）。\
  (3) `while(!flag)` 判断为真到调用 `pause()` 之间，若信号到达并执行 handler 把 flag 置 1，随后 `pause()` 仍会睡眠直到下一个信号（可能永不再来）；替代：先阻塞信号，循环中 `sigsuspend(&prev)` 原子解除阻塞并挂起（2 分）。
]
#answer[
  #strong[5.]（14 分）(1) `0x03D4` = `00 0011 1101 0100`；VPN = `0x0F`，VPO = `0x14`（2 分）；TLBI = `0x3`，TLBT = `0x03`（2 分）。\
  (2) TLB 组 3 中 tag `0x03` 有效且 PPN=`0x0D` $->$ #hl[命中]，无缺页，PPN=`0x0D`（3 分）。\
  (3) PA = `0x0D << 6 | 0x14 = 0x340 + 0x14 = 0x354`；`0x354` = `0011 0101 0100`：CO = `00` = 0，CI = `0101` = `0x5`，CT = `001101` = `0x0D`（4 分）。\
  (4) 缓存第 5 行 Valid=1、Tag=`0x0D` $->$ 命中，CO=0 处字节 = #hl[`0x36`]（2 分）。\
  (5) COW：fork 复制页表/区域，所有页标只读+私有 COW；任一进程写触发保护故障，内核分配新物理页、复制原页、更新 PTE 为可写、重新执行写指令（1 分？共 3 分：触发 1 + 复制 1 + 重启/更新 1）。
]
#answer[
  #strong[6.]（12 分）(1) `malloc(6)`：$6+4=10 -> 16$，头 `16|1 = 17 = 0x11`；`malloc(13)`：$13+4=17 -> 24$，头 `24|1 = 25 = 0x19`；`malloc(24)`：$24+4=28 -> 32$，头 `32|1 = 33 = 0x21`（每项 2 分，共 6 分）。\
  (2) 释放第三块 `16/1`：前块 `16/1`（前一分配位查前块脚部；第三块是已分配无脚部？隐式链表已分配块无脚部，判断前块分配位看前块自己的脚部需要前块是空闲？题目布局中第二块 `16/0` 空闲、有脚部，第三块前一块是 `16/0` 空闲——所以前块空闲；后块是结尾块 `0/1` 已分配，属于情况 3（前空闲后已分配）：与第二块合并，size = 16+16=32，更新第二块头部 `32/0` 与当前块脚部 `32/0`，返回第二块 bp；布局 `[16/1][32/0][0/1]`（4 分）。\
  (3) $P_0=8, P_1=16, P_2=24$，$max_(i<=2) P_i = 24$，$H_2=32$，$U_2=24/32=75%$（1 分）；释放后 $H_k$ 仍为 32（单调不减），历史最大负载仍 24，$U_k$ 仍为 75%（1 分）。
]
#answer[
  #strong[7.]（8 分）(1) `fd1` 打开项 A（偏移 0）、`fd2` 打开项 B（偏移 0）、`fd3=dup(fd1)` 共享 A。`Read(fd1)` 从 A 偏移 0 读 `'a'`（A 偏移 1）；`Read(fd2)` 从 B 偏移 0 读 `'a'`（B 偏移 1）；`Read(fd3)` 从 A 偏移 1 读 `'b'`。所以 `c1='a', c2='a', c3='b'`（4 分）。\
  (2) `fork` 后父子共享 fd1 指向的同一打开文件项（偏移共享，初始偏移 0）。子进程读 2 字节得 `ab`（共享偏移变 2）；父进程 `wait` 后从同一偏移继续读 2 字节得 `cd`（偏移变 4）。（4 分）\
  (3) 子进程 `fd = open("out.txt", O_WRONLY|O_CREAT|O_TRUNC, 0666); dup2(fd, STDOUT_FILENO); close(fd); execve("/bin/ls", ...);`（2 分，若写到 `open`+`dup2`+`close`+`execve` 即可）。
]
#answer[
  #strong[8.]（6 分）(1) 服务器 `getaddrinfo(NULL, port, AI_PASSIVE...)` $->$ `socket` $->$ `bind` $->$ `listen` $->$ 循环 `accept` $->$ 读写 `connfd` $->$ `close(connfd)`（2 分）；监听描述符是连接请求端点、服务器生命周期存在；已连接描述符是 accept 返回的每连接端点，服务完关闭（1 分）。\
  (2) 请求行 `<method> <uri> <version>`，响应行 `<version> <code> <msg>`（1 分）；200 成功、301 永久移动/重定向、404 找不到、501 未实现（1 分）。\
  (3) `QUERY_STRING = "3&4"`（1 分）；`Content-length` 与 `Content-type` 由 #hl[CGI 子进程（adder）] 输出，因为只有它知道动态内容长度与类型（1 分）。
]
#answer[
  #strong[9.]（6 分）(1) `cnt++` 被编译为 `L: load`、`U: add`、`S: store` 三条指令；两线程交错时可能都读到同一个旧值各自加 1 写回，丢失一次更新，所以 `cnt<2000`（2 分）。\
  (2) 带锁最终 `cnt=2000`（1 分）；`P(mutex)` 初始 1，互斥锁保证同一时刻只有一个线程在临界区（`cnt++`），进度图上 $s>=0$ 的禁止区域包住不安全区域，任何轨迹不能进入（2 分）。\
  (3) `slots=n, items=0, mutex=1`（1 分）；先 P 资源计数信号量再 P mutex 防止“持有 mutex 等资源、消费者等 mutex”的循环等待死锁（1 分）。
]
#answer[
  #strong[10.]（4 分）(1) 进程并发：隔离好、共享难、开销大；线程并发：共享数据容易、开销小、但竞争/死锁难调试、无意共享危险（2 分）。\
  (2) 四类：1 未保护共享变量（例 `badcnt`；用 P/V）；2 跨调用保持状态（例 `rand/srand`；改 `rand_r` 状态参数化）；3 返回静态变量指针（例 `ctime`；调用者缓冲或 lock-and-copy，`ctime_r`）；4 调用线程不安全函数（改为调用线程安全函数）（2 分）。
]

= B 卷（提高，100 分）

#qhead(1, 10)[#strong[链接、共享库与打桩]]
(1) 解释 `gcc -shared -fpic -o libx.so a.c b.c` 中各选项含义；为什么共享库代码能被多个进程共享？\
(2) 写出用 `--wrap` 在链接时拦截 `malloc/free` 的关键代码与链接命令；运行时打桩为什么用 `dlsym(RTLD_NEXT, "malloc")`？\
(3) 静态库循环依赖 `libA.a` 与 `libB.a` 互相引用，写出两种解决办法。

#qhead(2, 10)[#strong[fork 与进程图（含 atexit）]]
```c
void end(void) { printf("E\n"); }
int main() {
    if (Fork() == 0) atexit(end);
    if (Fork() == 0) printf("0\n"); else printf("1\n");
    exit(0);
}
```
(1) 共有几个进程？分别由谁创建？\
(2) 每个进程输出的完整序列是什么？\
(3) 所有合法输出需满足哪些偏序约束？总共有几个进程打印了 `E`？

#qhead(3, 10)[#strong[信号与竞争]]
(1) 解释 `sigsuspend(&prev)` 等价于哪三行代码的原子版本，为什么它能消除 `while(!pid) pause()` 的竞争？\
(2) 在 shell 中 `fork` 前阻塞 `SIGCHLD`、子进程 `execve` 前恢复掩码、父进程 `addjob` 后再恢复，各步防止了什么？\
(3) 用 `alarm(sec)` + `SIGALRM` + `siglongjmp` 写超时控制的流程（伪代码），并指出 handler 中哪些函数安全/不安全。

#qhead(4, 14)[#strong[虚拟内存：Core i7、TLB 与 COW]]
(1) Core i7 4 级页表中 36 位 VPN 如何划分？每级表多少项、每项覆盖多大区域（写出 512GB/1GB/2MB/4KB 的对应级别）？`CR3` 作用？\
(2) 某系统 32 位 VA、4KB 页、4 字节 PTE，单级页表多大？两级页表每级多少项？说明多级页表为何省内存。\
(3) `execve` 加载新程序时虚拟内存做了什么？`.text/.data/.bss/栈` 分别由什么对象支撑（文件/匿名）？\
(4) 两个进程 `mmap` 同一文件分别用 `MAP_SHARED` 与 `MAP_PRIVATE`，一个写文件首字节，行为如何不同？

#qhead(5, 12)[#strong[分配器：显式空闲链表与利用率]]
(1) 32 位系统显式空闲链表：头部 4B、脚部 4B、pred/succ 各 4B，对齐 4B/8B；求最小空闲块与最小已分配块（有/无脚部），以及四种组合下的最小块大小。\
(2) 显式链表释放块时有哪两种情况（LIFO/地址有序）？各自的优缺点？LIFO 插入的四种合并情况如何操作链表？\
(3) 空闲链表按块大小升序排列时，首次适配、最佳适配、最差适配分别选哪个块？若某时刻聚合负载历史最大 200KB、堆 256KB，求峰值利用率；为降低外部碎片可用什么策略（列两种）。

#qhead(6, 10)[#strong[系统级 I/O 综合]]
(1) 写出 `rio_readn` 处理短读、EOF、`EINTR` 的核心循环（伪代码）。为什么 `rio_readlineb` 不能与 `rio_readn` 在同一 fd 上混用？\
(2) 程序在 `fork` 前用 `printf` 输出了不带换行的 `"hi"`（未 `fflush`），然后 `fork` 后父子都 `exit`；最终可能看到几个 `"hi"`？为什么？\
(3) `fstatcheck 3 < foo.txt` 为什么报 EBADF？写出 shell 在 `fork` 与 `execve` 间的重定向伪代码。

#qhead(7, 10)[#strong[网络编程与并发 HTTP 服务器]]
(1) 解释监听描述符与已连接描述符；`fork` 并发服务器中父/子各自应关闭哪些描述符，用引用计数说明不关闭会怎样。\
(2) 写出 HTTP/1.1 的一个 GET 请求示例（含必要报头）；说明 `Transfer-Encoding: chunked` 的格式与优点；HTTP/1.0 与 1.1 的两个区别。\
(3) 实验 httpserver 如何防目录穿越、如何异步回收子进程、如何处理客户端中途断开导致的 `SIGPIPE`？`SIGCHLD` handler 为何要 `SA_RESTART`？

#qhead(8, 12)[#strong[并发：读者-写者、死锁、线程安全]]
(1) 第一类读者-写者：写出 reader 与 writer 的伪代码，指出 `readcnt`、`mutex`、`w` 初值与作用；为什么写者可能饥饿？\
(2) 线程 A：`P(a); P(b); V(b); P(c); V(c); V(a)`；线程 B：`P(c); P(b); V(b); V(c)`。是否死锁？给出等待关系证明。\
(3) `echo_cnt` 是线程安全的吗？可重入吗？为什么？`gethostbyname_ts` 的加锁-复制需要深拷贝哪些成员？

#qhead(9, 12)[#strong[并行性能与内存一致性]]
(1) 某并行程序 1 核时间 $T_1=8.0s$，4 核 $T_4=2.5s$，串行版本 1 核时间 $T_s=9.6s$。求相对加速比、绝对加速比、4 核效率。\
(2) 串行比例 30%，可并行 70%，求 8 核 Amdahl 加速比与无限核极限；若想达到 5 倍加速，串行比例最多多少？\
(3) 两个线程：T1 `Wa: a=2; Rb: print(b);`；T2 `Wb: b=200; Ra: print(a);`；初始 $a=1,b=100$。按 (Ra 打印值, Rb 打印值) 给出所有可能的顺序一致输出，说明哪个不可能及原因；非一致 write-back 缓存会出现什么异常结果？snoopy 缓存如何避免？

== B 卷答案与评分要点

#answer[
  #strong[1.]（10 分）(1) `-shared` 生成共享目标文件；`-fpic` 生成位置无关代码（通过 GOT 间接访问全局数据，可重定位到任意虚拟地址）（2 分）；多个进程通过虚拟内存把各自虚拟页映射到同一物理页共享库代码（1 分）。\
  (2) `mymalloc.c` 定义 `__wrap_malloc`（内部调 `__real_malloc`）与 `__wrap_free`；链接 `gcc -Wl,--wrap,malloc -Wl,--wrap,free -o intl int.o mymalloc.o`（2 分）；`--wrap` 把对 `malloc` 的未定义引用解析到 `__wrap_malloc`，把 `__real_malloc` 解析到真 `malloc`；运行时打桩的 `dlsym(RTLD_NEXT,"malloc")` 在动态链接器搜索顺序中找当前对象之后的“下一个” `malloc`，即 libc 的真实实现，避免递归调用自己（2 分）。\
  (3) 命令行重复写库：`gcc main.o libA.a libB.a libA.a`（或 `-Wl,--start-group libA.a libB.a -Wl,--end-group`）（3 分）。
]
#answer[
  #strong[2.]（10 分）(1) 4 个进程（2 分）：P0 主进程；第一次 fork 产生 P1（子进程，注册 `atexit(end)`）；第二次 fork 时 P0 产生 P0c、P1 产生 P1c（P1c 继承 P1 的 atexit 表），共 4 个（2 分）。\
  (2) P0：打印 `1`（无 end）$->$ `1`；P0c：打印 `0` $->$ `0`；P1：`1` 后 `exit` 触发 `end` $->$ `1 E`；P1c：`0` 后 `exit` 触发 `end` $->$ `0 E`（3 分）。\
  (3) 偏序：每个进程内部 `0/1` 在 `E` 前；P1/P1c 打印 `E`；总长 6（两个 0、两个 1、两个 E）；第一个 E 可在任一 1 或 0 后，但两个 E 分别对应 P1/P1c 的前置输出；共 2 个进程打印 `E`（3 分）。
]
#answer[
  #strong[3.]（10 分）(1) `sigsuspend(&prev)` 等价于原子执行 `sigprocmask(SIG_SETMASK,&prev,NULL); pause(); sigprocmask(SIG_SETMASK,&mask,NULL);`（2 分）；它把“解除阻塞”和“进入睡眠”变成一个不可分割操作，信号要么在解除前被阻塞（不会丢失，仍在 pending），要么在原子操作之后到达并唤醒 `sigsuspend`，不存在检查与挂起之间的窗口（2 分）。\
  (2) `fork` 前阻塞 `SIGCHLD`：防止子进程在 `addjob(pid)` 之前结束、handler 先 `deletejob` 的竞争（2 分）；子进程 `execve` 前恢复原掩码：避免新程序继承被阻塞的 `SIGCHLD`；父进程 `addjob` 后再恢复：此时作业表已记录，`SIGCHLD` 到达后 handler 能正确删除（2 分）。\
  (3) 伪代码：`if (sigsetjmp(buf,1)==0) { fork 子进程; alarm(sec); waitfg(pid); alarm(0); } else { alarm(0); 清理作业表; return; }`；handler：`write(1,"Timeout!\n",9); kill(-pid,SIGKILL); siglongjmp(buf,1);`（2 分）。安全函数：`write`、`kill`、`siglongjmp`；不安全：`printf`、`malloc`、`exit`（若多写不扣，漏关键扣 1 分）。
]
#answer[
  #strong[4.]（14 分）(1) 36 位 VPN = VPN1(9)+VPN2(9)+VPN3(9)+VPN4(9)，VPO 12 位（2 分）；每级表 $2^9=512$ 项（1 分）；L4 每项覆盖 512GB、L3 1GB、L2 2MB、L1 4KB（2 分）；`CR3` 存放当前进程 L4 页表物理基址（1 分）。\
  (2) 单级页表：$2^20$ 个 PTE × 4B = 4MB（1 分）；两级每级 $2^10=1024$ 项（1 分）；未分配区域的第一级 PTE 置空，不需要为其分配第二级页表，多个进程/稀疏地址空间时大幅节省（1 分）。\
  (3) `execve` 释放旧 `vm_area_struct` 和页表，创建新区域与页表：`.text/.data` 由可执行文件（普通文件）支撑，`.bss` 与栈由匿名文件（demand-zero）支撑，PC 设为入口，按需缺页（2 分）。\
  (4) `MAP_SHARED` 写首字节会修改文件（写回/共享页，其他映射者可见）；`MAP_PRIVATE` 初始映射只读+COW，写触发保护故障分配私有页，只改本进程视图，文件不变（2 分）。
]
#answer[
  #strong[5.]（12 分）(1) 空闲块 $= 4+4+4+4=16$B；已分配块（头+脚）$4+1+4=9 ->$ 单字对齐 12 / 双字对齐 16；已分配块（仅头）$4+1=5 ->$ 单字 8 / 双字 8；最小块取 max(空闲, 已分配)：四种组合均为 16B（4 分）。\
  (2) LIFO：插到链表头，$O(1)$，碎片较多；地址有序：按地址顺序插入，需搜索（$O($空闲块数$)$），碎片较少（2 分）。四种合并：1 前/后均分配：直接插头；2 后空闲：摘下后块、合并、插头；3 前空闲：摘下前块、合并、插头；4 前后都空闲：两都摘下、三者合并、插头（2 分）。\
  (3) 升序链表：首次适配选第一个够大的（即最小够用）；最佳适配选最小够用（与前者相同）；最差适配选最大块（链表尾）（2 分）；$U = 200/256 = 78.125%$（1 分）；降低外部碎片：分离空闲链表、首次/最佳适配、延迟合并、边界标记合并、预测性分割阈值等（任写两种 1 分）。
]
#answer[
  #strong[6.]（10 分）(1) 循环 `nleft>0`：`read`；若 `<0` 且 `errno==EINTR` 继续，否则返回 $-1$；若 `==0` 为 EOF break；否则 `nleft-=nread; bufp+=nread`；返回 `n-nleft`（3 分）。`rio_readlineb` 使用 `rio_t` 内部缓冲：它可能一次 `read` 把数据多读进用户态缓冲，内核文件偏移已推进；`rio_readn` 无缓冲直接从内核读，二者混用会丢失缓冲中剩余数据或错位（2 分）。\
  (2) 可能看到 2 个 `"hi"`：`"hi"` 无换行留在父进程 stdio 缓冲区未刷出；`fork` 复制整个用户地址空间（包括 stdio 缓冲区），父子各自 `exit` 时刷出各自副本，所以输出两次（2 分）。\
  (3) shell 重定向的是 fd 0，并把临时 fd 3 关闭：`fd=open("foo.txt",O_RDONLY); dup2(fd,0); close(fd);`，`execve` 后 `fstatcheck` 对 3 调用 `fstat(3)` 得到 EBADF（3 分）。
]
#answer[
  #strong[7.]（10 分）(1) 监听描述符：服务器启动时创建、接受连接请求、生命周期同服务器；已连接描述符：每次 accept 返回、代表一个客户端连接、服务完即关闭（1 分）。fork 后父子各持有 listenfd 与 connfd 副本（refcnt=2）：子进程应 `close(listenfd)`（否则服务器退出后端口仍被占，重启 Address already in use）；父进程应 `close(connfd)`（否则连接项引用计数不归零，连接不释放、fd 泄漏）（3 分）。\
  (2) 示例：`GET /index.html HTTP/1.1\r\nHost: www.example.com\r\nConnection: keep-alive\r\n\r\n`（2 分）；chunked：`Transfer-Encoding: chunked`，正文每块前写十六进制长度+CRLF，最后 `0\r\n\r\n` 结束；无需缓冲整个响应、边生成边发（2 分）；1.0 每事务新连接 vs 1.1 持久连接；1.1 必须 Host 头；1.1 支持 chunked/缓存（任两点，1 分）。\
  (3) 目录穿越：URI 含 `..` 返回 403；异步回收：`SIGCHLD` handler `while(waitpid(-1,NULL,WNOHANG)>0);`（保存/恢复 errno）；SIGPIPE：`signal(SIGPIPE,SIG_IGN)`，写失败返回 EPIPE 不杀进程；`SA_RESTART` 让被信号打断的慢系统调用（如 `accept`）自动重启，避免 `EINTR` 处理（1 分）。
]
#answer[
  #strong[8.]（12 分）(1) `readcnt=0, mutex=1, w=1`。Reader：`P(mutex); readcnt++; if(readcnt==1) P(w); V(mutex); 读; P(mutex); readcnt--; if(readcnt==0) V(w); V(mutex);`；Writer：`P(w); 写; V(w);`（4 分）。写者饥饿：`w` 队列中当最后一个读者 `V(w)` 时，可能唤醒等待的读者而不是写者，新到读者不断插队，写者可能一直等待（2 分）。\
  (2) 不会死锁：A 申请 b 时持有 a，申请 c 时已释放 b 只持 a；B 申请 b 时持有 c，之后不再申请（2 分）；等待边：A 等 b（B 持 b 时 B 会释放 b，不再等其他）、B 等 b（A 在 `P(b)/V(b)` 段不阻塞）、A 等 c（B 持 c 时会申请 b 并释放 c）；等待图无环（2 分）。\
  (3) `echo_cnt` 线程安全（`byte_cnt/printf` 在互斥锁内，`pthread_once` 初始化一次），不可重入（访问静态共享 `byte_cnt` 与 `mutex`，信号处理中重入会自死锁）（2 分）。深拷贝 `hostent` 的 `h_name`、`h_aliases` 数组及每个字符串、`h_addr_list` 数组及每个 `h_length` 地址，结构体本身也复制到堆（2 分）。
]
#answer[
  #strong[9.]（12 分）(1) 相对 $S_4=T_1/T_4=8.0/2.5=3.2$；绝对 $S_4^"abs"=T_s/T_4=9.6/2.5=3.84$；效率 $E_4=3.2/4=80%$（或绝对效率 96%，答案需说明基准；各 1 分，共 3 分）。\
  (2) $k=8, p=0.7$：$T_8=0.7T/8+0.3T=0.0875T+0.3T=0.3875T$，加速比 $1/0.3875 approx 2.58$；极限 $T_oo=0.3T$，加速比 $3.33$（2 分）。要达到 5 倍：$1/(1-p+p/k)>=5$，$k->oo$ 时 $1/(1-p)>=5$ $->$ $1-p<=0.2$ $->$ 串行比例 $<=20%$（2 分）。\
  (3) 顺序一致输出（按 Ra,Rb）：可能 $(2,100)$（Wa $->$ Rb $->$ Wb $->$ Ra）、$(2,200)$（两写先）、$(1,200)$（Wb $->$ Ra $->$ Wa $->$ Rb）；不可能 $(1,100)$——要 Ra=1 需 Ra 在 Wa 前，要 Rb=100 需 Rb 在 Wb 前，但线程序 `Wa<Rb` 与 `Wb<Ra` 形成环（3 分）。非一致 write-back 缓存可能各自读到旧值（a=1、b=100）违反顺序一致；snoopy 协议给缓存块标 I/S/E，写 E 块/读到写请求时提供最新值并置 S、其他副本置 I，保证一致视图（2 分）。
]
