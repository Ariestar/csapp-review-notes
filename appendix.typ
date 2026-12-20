#import "template.typ": *

= 附录

== 附录 A　跨章对比速查表

=== A.1 静态链接 vs 动态链接 vs 运行时加载

#table(
  columns: (0.95fr, 1.4fr, 1.45fr, 1.35fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([维度], [静态库 `.a`], [共享库 `.so`（加载时）], [`dlopen`（运行时）]),
  [链接时刻], [编译/链接时], [程序加载时（execve $->$ ld-linux.so）], [程序运行中显式调用],
  [库代码], [被复制进可执行文件], [运行时映射共享库代码段], [按需映射],
  [命令], [`ar rcs libx.a a.o b.o`；`gcc -static ... libx.a`], [`gcc -shared -fpic -o libx.so ...`；`gcc ... libx.so`], [`-shared -fpic`；`gcc -ldl`；`dlopen/dlsym/dlclose`],
  [更新库], [重新链接应用], [替换 `.so`（ABI 兼容）], [替换 `.so`],
  [内存/磁盘], [每进程一份副本], [多进程共享同一物理页（第 9 章）], [多进程共享],
  [符号解析], [按命令行顺序扫描，`.o` 在前、`.a` 在后], [动态链接器在加载时重定位], [`dlsym` 运行时查找],
  [典型工具/证据], [`ar -t`、`nm`、`ldd` 说 not dynamic], [`ldd` 列出 `libc.so.6`], [`ldd` 不列目标 `.so`；`LD_PRELOAD` 可打桩],
)

=== A.2 进程 vs 线程

#table(
  columns: (1.1fr, 1.8fr, 1.8fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([维度], [进程], [线程]),
  [地址空间], [各自独立（私有虚拟地址空间）], [共享同一进程的代码、数据、堆、共享库],
  [私有部分], [PCB、寄存器、栈、fd 表], [线程上下文（寄存器、条件码、SP、PC）、自己的栈、TID],
  [共享部分], [通过 IPC/共享内存/文件], [全局变量、堆、打开文件、信号处理函数],
  [创建/切换开销], [大（Linux 约 20K 周期创建+回收）], [小（约 10K 或更少）],
  [隔离性/调试], [隔离好，易调试], [共享带来竞争/死锁，难调试],
  [并发模型], [fork 后父子对等并发], [pthread / 线程池 / 预线程化],
  [适用], [强隔离（浏览器标签、服务隔离、Tiny 并发版）], [共享数据、高并发 I/O、并行计算（psum、矩阵乘）],
)

=== A.3 隐式空闲链表 vs 显式空闲链表 vs 分离空闲链表

#table(
  columns: (1.05fr, 1.35fr, 1.5fr, 1.5fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([维度], [隐式空闲链表], [显式空闲链表], [分离空闲链表]),
  [空闲块如何找到], [按块大小“跳过”已分配块遍历全部块], [只有空闲块在双向链表中，遍历空闲块], [按大小类分多个空闲链表],
  [块格式], [头（size | a）；空闲块加脚部], [空闲块：头 + pred/succ 指针 + 脚部], [各大小类链表；块结构同显式或隐式],
  [最小块], [8B（32 位）/16B（64 位）], [更大（需容纳头+2 指针+脚）], [较大（最少能放指针）],
  [分配时间], [$O($总块数$)$ 最坏], [$O($空闲块数$)$], [近似 $O(log n)$ / $O(1)$ 小类],
  [释放时间], [$O(1)$ 带边界标记合并], [$O(1)$（LIFO）或 $O($空闲块数$)$（地址有序）], [合并 + 插回对应类],
  [利用/放置策略], [首次/下次/最佳适配], [同左；LIFO 碎片多、地址有序碎片少], [首次适配近似最佳适配；极端每块一类 = 最佳适配],
  [优缺点], [实现简单，分配线性慢，实际 `malloc` 不用], [alloc 更快但代码复杂、需维护指针], [吞吐高、利用率好，实际分配器常用],
)

=== A.4 迭代式 Web 服务器 vs 并发式 Web 服务器

#table(
  columns: (1.1fr, 1.55fr, 1.55fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([维度], [迭代（Tiny / echoserveri）], [并发（fork / 线程 / 预线程化）]),
  [服务方式], [一次一个连接，处理完 `Close(connfd)` 才 `accept` 下一个], [每个连接由独立子进程或线程（或任务队列）处理],
  [慢客户端影响], [阻塞整个服务器（用户去吃午饭，其他客户端等）], [只阻塞对应子进程/线程],
  [代码要点], [`accept → echo/CGI → close` 循环], [父进程 `close(connfd)`、子进程 `close(listenfd)`、`SIGCHLD` 循环回收、线程 `detach` + 传堆参数],
  [资源问题], [无 fd 泄漏但无并发], [fd 引用计数、僵尸进程、`SIGPIPE`、线程安全],
  [实验证据], [Tiny 顺序服务；`serve_dynamic` 的 `Wait(NULL)` 阻塞], [httpserver：慢下载时另一请求 0.001291s 返回；200 请求前后 fd 均为 4、无僵尸],
)

=== A.5 三个 psum 版本对比

#table(
  columns: (0.95fr, 1.7fr, 1.6fr, 1.35fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([版本], [写法], [瓶颈], [结果（8 核讲义/实验）]),
  [psum-mutex], [每次 `P(&mutex); gsum+=i; V(&mutex)`], [锁竞争 + 每次加锁开销 + 上下文切换], [越并行越慢（1 核 51s，4 核 790s）；实验 4 线程 9.54s vs 1 线程 1.21s],
  [psum-array], [每线程写 `psum[myid] += i`], [仍每元素一次内存读改写（缓存/带宽）], [比 mutex 快几个数量级；实验 4 线程 0.3222s，加速比 0.10（相对串行 0.0334s）],
  [psum-local], [循环内局部变量 `sum += i`，结束写一次 `psum[myid]`], [多线程超核数后受内存带宽/调度限制], [最优：4 线程 $S=3.28, E=0.82$；8/16 线程 $E=0.34/0.20$],
)

== 附录 B　核心函数/系统调用速查表

#table(
  columns: (1.55fr, 2.65fr),
  align: (left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([函数], [要点]),
  [`pid_t fork(void)`], [调用一次返回两次：子 0、父得子 PID；子进程独立地址空间副本、共享打开文件项（偏移共享）；失败 $-1$],
  [`int execve(path, argv, envp)`], [替换当前进程映像；覆盖代码/数据/堆/栈，保留 PID、fd、信号上下文；成功不返回，失败 $-1$],
  [`pid_t wait(int *status)`], [挂起直到任一子进程终止，返回其 PID；状态宏 `WIFEXITED/WEXITSTATUS/WIFSIGNALED/WTERMSIG`],
  [`pid_t waitpid(pid, *status, options)`], [等指定进程；`pid=-1` 任意子进程；`WNOHANG` 不阻塞（无终止子进程返回 0）；`WUNTRACED` 也报停止],
  [`void exit(int status)`], [终止整个进程（所有线程）；调用一次永不返回；`_exit` 不刷 stdio 缓冲],
  [`pid_t getpid()/getppid()`], [当前进程 PID / 父进程 PID],
  [`int kill(pid_t pid, int sig)`], [向进程/进程组（负 pid）发送信号；成功 0，失败 $-1$],
  [`sighandler_t signal(signum, handler)`], [安装处理函数；`SIG_IGN` 忽略、`SIG_DFL` 默认；老接口语义不可移植],
  [`int sigaction(signum, &act, &old)`], [可移植安装；`sa_mask`、`sa_flags=SA_RESTART`；CS:APP `Signal` 封装],
  [`int sigprocmask(how, &set, &old)`], [`SIG_BLOCK/SIG_UNBLOCK/SIG_SETMASK`；修改阻塞掩码；`sigemptyset/sigfillset/sigaddset/sigdelset` 构造集合],
  [`int sigsuspend(&mask)`], [原子地“设掩码并挂起直到信号，再恢复原掩码”；用于无竞争地等待信号],
  [`int setjmp(jmp_buf env) / void longjmp(env, i)`], [保存/恢复寄存器上下文；`setjmp` 首次返回 0，`longjmp` 使其返回 `i`；只能跳回活跃栈帧；`sigsetjmp/siglongjmp` 还保存/恢复信号掩码],
  [`int open(path, flags, mode)`], [返回最小可用 fd；`O_RDONLY/O_WRONLY/O_RDWR/O_CREAT/O_TRUNC/O_APPEND`；失败 $-1$],
  [`ssize_t read/write(fd, buf, n)`], [返回实际字节数；短读/短写不是错误；$-1$ 错误，`EINTR` 重试],
  [`int close(int fd)`], [关闭 fd，引用计数减到 0 才释放打开文件项；多线程中检查返回值],
  [`int dup(int old) / int dup2(int old, int new)`], [复制 fd 表项共享打开文件项；`dup2` 指定新 fd 号（若已打开先关闭）；重定向基础],
  [`int stat/fstat/lstat(path/fd, &stat)`], [读取元数据：`st_mode`（`S_ISREG/S_ISDIR`、`S_IRUSR`）、`st_size`、`st_mtime` 等],
  [`ssize_t rio_readn/rio_writen(fd, buf, n)`], [无缓冲；处理短读/短写与 `EINTR`；`rio_readn` 仅 EOF 短返回；`rio_writen` 不短返回],
  [`rio_readinitb/rio_readlineb/rio_readnb`], [带缓冲；`rio_t` 保存 fd/缓冲区/未读字节；`readlineb` 读到 `\n` 或 maxlen 并补 `\0`；可与 `readnb` 交错，不与 `readn` 混用],
  [`void *mmap(void *start, size_t len, int prot, int flags, int fd, off_t off)`], [映射文件/匿名内存；`PROT_READ/WRITE`；`MAP_SHARED/MAP_PRIVATE/MAP_ANON`；返回映射起始地址],
  [`int munmap(void *start, size_t len)`], [解除映射],
  [`void *sbrk(intptr_t incr)`], [扩展/收缩堆（`brk` 指针），`malloc` 内部使用；失败返回 $-1$],
  [`void *malloc(size_t size) / void free(void *p)`], [分配 16B(x86-64)/8B(x86) 对齐块；`size=0` 返回 NULL；`free(p)` 的 p 必须来自分配器；`calloc` 清零、`realloc` 改大小],
  [`int socket/accept/bind/listen/connect`], [`socket(AF_INET,SOCK_STREAM,0)` 创建端点；服务器 `bind → listen → accept`（返回新 connfd）；客户端 `connect`；失败 $-1$],
  [`int getaddrinfo(host, service, &hints, &result)`], [返回 `addrinfo` 链表；`freeaddrinfo` 释放；`gai_strerror` 报错；`ai_family/ai_socktype/ai_protocol/ai_addr/ai_addrlen`；客户端遍历 connect，服务器遍历 bind],
  [`int getnameinfo(sa, salen, host, hostlen, serv, servlen, flags)`], [套接字地址 $->$ 主机/服务名；`NI_NUMERICHOST` 返回数字地址],
  [`pthread_t pthread_create/self`], [`pthread_create(&tid, NULL, fn, arg)`；`pthread_self()` 取 TID；默认 joinable],
  [`pthread_join/detach/exit/cancel/once`], [join 回收可结合线程；detach 分离自动回收；`pthread_exit` 只结束当前线程；`pthread_once(&once, init)` 只初始化一次],
  [`sem_init/sem_wait/sem_post`], [`sem_init(&s, 0, val)`；`sem_wait` = P；`sem_post` = V；CS:APP 包装 `P/V`；不变量 $s>=0$],
  [`pthread_mutex_init/lock/unlock`], [互斥锁，等价二元信号量；`pthread_mutex_destroy` 销毁],
)

== 附录 C　公式与常量速查

#method("地址翻译与存储")[
  + 虚拟地址空间 $N=2^n$、物理地址空间 $M=2^m$、页大小 $P=2^p$；VPN 位数 $= n-p$，VPO 位数 $= p$；PPN 位数 $= m-p$，PPO $= p$（恒等于 VPO）。
  + 物理地址 $= "PPN" << p | "VPO"$；PTE 地址 $= "PTBR" + "VPN" times$ PTE 大小；实际 Core i7 用 4 级页表（VPN 拆 4×9 位）。
  + TLB 组数 $T=2^t$：TLBI $= t$ 位（VPN 低 $t$ 位），TLBT $= (n-p-t)$ 位（VPN 高段）。
  + 缓存：块大小 $B=2^b$ $->$ CO $= b$ 位；行数 $C=2^c$ $->$ CI $= c$ 位；CT $= m - b - c$ 位（物理寻址）。
  + 峰值利用率 $U_k = (max_(i <= k) P_i) / H_k$；聚合负载 $P_k$ 为当前已分配负载总和；堆大小 $H_k$ 单调不减。
  + 块大小计算：`asize = align_up(size + 头部 + 脚部/指针开销, 对齐)`；头部值 $= "asize" | 1$（已分配）；空闲块 $= "asize" | 0$，头脚同值。
]

#method("并行性能与 Amdahl")[
  + 加速比 $S_p = T_1 / T_p$；效率 $E_p = S_p / p = T_1/(p T_p)$；绝对加速比 $T_1$ 取串行版本，相对加速比 $T_1$ 取并行版本 1 核。
  + Amdahl：$T_k = p T/k + (1-p) T$；$T_oo = (1-p) T$；最大加速比 $1/(1-p)$。
  + 例：$T=10, p=0.9, k=9$ $->$ $T_9 = 1.0 + 1.0 = 2.0$，$T_oo = 1.0$。
  + 线程数 $>$ 核数时加速比受核数与内存带宽限制，效率下降；锁竞争、同步、串行部分、负载不均、伪共享都会降低效率。
]

#method("时间/空间/编号小公式")[
  + `fork` 嵌套 $n$ 次（每次所有存活进程都 fork）$->$ $2^n$ 个进程/输出行；`fork` 一次 $->$ 2 个进程。
  + 段错误/保护异常：虚拟地址不在任何 `vm_area_struct` 或权限不符 $->$ `SIGSEGV`；缺页是 fault，处理后重新执行当前指令。
  + fd 编号：`open` 返回当前进程表最小未用非负整数；标准输入/输出/错误 = 0/1/2。
  + 端口：16 位；临时端口由客户端内核分配；熟知端口 7/22/25/80；连接由套接字对唯一确定。
]

== 附录 D　高频易错点 60 条（考前速扫）

#table(
  columns: (0.4fr, 3.0fr),
  align: (center, left),
  stroke: 0.35pt + rgb("#C9D3E0"),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([序], [易错点（按章）]),
  [7.1], [`.bss` 不占文件空间但占内存；`.data` 才存初值；`.symtab` 不加载进内存；只有可执行文件需要段头表，可重定位文件需要节头表],
  [7.2], [`static` 函数/全局变量是局部符号（`x.1/x.2`）；普通局部自动变量不在符号表；`extern int x;` 是引用不是定义],
  [7.3], [强 = 函数/已初始化全局；弱 = 未初始化全局；强+强 $->$ 链接错；强+弱 $->$ 强；弱+弱 $->$ 任选；`-fno-common` 已默认],
  [7.4], [`R_X86_64_PC32` 的 `addend=-4`；`refaddr = 节地址 + r.offset`；一定用“下一条指令地址 + 值 = 目标”反验；`R_X86_64_32` 是绝对地址],
  [7.5], [静态库必须放在命令行右侧；循环依赖要重复库或用 `--start-group/--end-group`；`-static` 使用静态库，`ldd` 说 not dynamic],
  [7.6], [共享库加载时链接 vs 运行时 `dlopen/dlsym/dlclose`；`ldd` 不显示运行时加载的库；`-fPIC` 生成位置无关代码],
  [7.7], [编译时打桩 = 宏 + 自定义头文件；链接时 = `--wrap,malloc` + `__wrap_malloc/__real_malloc`；运行时 = `LD_PRELOAD` + `dlsym(RTLD_NEXT)`],
  [8.1], [中断异步返回 `I_next`；陷阱同步返回 `I_next`；故障同步重新执行 `I_current`（或终止）；终止不返回；系统调用是陷阱],
  [8.2], [系统调用号在 `%rax`，参数 `%rdi,%rsi,%rdx,%r10,%r8,%r9`，返回 `%rax`，$-4095$ 到 $-1$ 是错误],
  [8.3], [并发 = 时间区间重叠；进程 = 逻辑控制流 + 私有地址空间；内核不是独立进程，借当前进程上下文运行],
  [8.4], [`fork` 调用一次返回两次；子进程地址空间独立、打开文件共享（偏移共享）；`exit` 一次不返回；`execve` 成功不返回],
  [8.5], [`fork` 后地址空间变量独立；`exit` 终止整个进程 vs `return` 返回上层继续执行；`fork` 前刷新 stdio 缓冲避免重复输出],
  [8.6], [进程图边是 happens-before；任何拓扑序可行；判断输出先看每个进程内部顺序],
  [8.7], [僵尸 = 子已终止父未回收（`wait/waitpid`）；孤儿 = 父先终止被 init 收养；`wait` 只等子进程；`WNOHANG` 不阻塞],
  [8.8], [`WIFEXITED/WEXITSTATUS` 正常退出；`WIFSIGNALED/WTERMSIG` 信号终止；两者不要混用],
  [8.9], [`execve` 覆盖代码/数据/堆/栈，保留 PID、fd、信号上下文；argv[0]=filename；argv[argc]=NULL、envp[n]=NULL；`environ` 指向 envp],
  [8.10], [信号 ID 1–30；唯一信息是 ID；pending/blocked 位向量；同类型最多一个 pending；信号不排队；blocked 信号可 pending 不接收],
  [8.11], [接收判定 `pnb = pending & ~blocked`，取最小非零位；处理函数返回后继续处理其他 pending，再回主流程],
  [8.12], [`SIGKILL`/`SIGSTOP` 不能捕获/忽略；Ctrl-C 发前台进程组 `SIGINT`；Ctrl-Z 发 `SIGTSTP`；`kill(pid,sig)` 负 pid 表示进程组],
  [8.13], [handler 与主程序并发；同类型信号隐式阻塞；G0–G5；只用异步信号安全函数；`write` 是唯一安全输出；SIO 可用],
  [8.14], [handler 保存/恢复 `errno`；共享标志 `volatile`/`volatile sig_atomic_t`；保护共享结构时阻塞所有信号],
  [8.15], [`SIGCHLD` handler 必须循环 `waitpid(-1,NULL,WNOHANG)` 直到 0/ECHILD；信号不排队不能计数],
  [8.16], [`sigaction` 可移植，`SA_RESTART` 自动重启慢系统调用；`sigprocmask` 保存 `prev_mask` 再恢复],
  [8.17], [fork 前阻塞 `SIGCHLD` 防 `addjob/deletejob` 竞争；子进程 execve 前恢复掩码；`sigsuspend` 原子解除阻塞并挂起],
  [8.18], [`setjmp` 首次返回 0，`longjmp(buf,i)` 使其返回 i；只能跳回活跃栈帧；`sigsetjmp(buf,1)` 保存信号掩码],
  [8.19], [`alarm(sec)` 发 `SIGALRM`；超时 handler 用 `write` + `kill` + `siglongjmp`；`alarm(0)` 取消定时器],
  [9.1], [VM 三大作用：缓存、内存管理、保护；页表在 DRAM 中是内核数据结构；PTE 有效位 0 表示不在内存（缺页）],
  [9.2], [DRAM 缓存全相联、页大、写回；缺页处理选牺牲页、调页、更新 PTE、重新执行指令；工作集 $>$ 主存会抖动],
  [9.3], [VPO 与 PPO 恒等；PPN 来自 PTE；VPN 来自 VA 高位；不要混淆虚拟页号与物理页号],
  [9.4], [TLB 是组相联硬件缓存：TLBI 选组、TLBT 匹配 tag；TLB 命中省一次访存；TLB 未命中 $!=$ 缺页],
  [9.5], [多级页表省空间；k 级页表 VPN 分 k 段，VPO 不变；PTBR/CR3 指向最顶层页表],
  [9.6], [Core i7：36 位 VPN = 4×9，VPO 12，PPN 40；4 级页表；L1 32KB 8 路 64 组 64B 行；VIPT],
  [9.7], [Linux VA：代码约 0x400000 起，堆向上经 brk，栈向下，内核在高地址；`vm_area_struct` 记录区域权限；缺页查区域判段错误/保护],
  [9.8], [`mmap` 参数 prot/flags/fd/offset；文件映射与匿名映射；`MAP_PRIVATE` 写时复制、`MAP_SHARED` 写回文件],
  [9.9], [共享对象不同 VA 映射同一物理页；COW 初始只读、写触发保护故障分配新页；fork 复制页表并标 COW；execve 重建区域],
  [9.10], [malloc 16B 对齐（x86-64）；`malloc(0)` 返回 NULL；不能移动已分配块（无紧缩）；吞吐率与利用率冲突],
  [9.11], [内部碎片看块内浪费；外部碎片看空闲块分散；$U_k$ 分子是历史最大聚合负载，不是当前负载],
  [9.12], [隐式链表：头部 `size|a`，空闲块有脚部；按 `p + (*p & -2)` 跳下一块；首次/下次/最佳适配],
  [9.13], [块大小 = align_up(size + 头 + 脚/指针, 对齐) 且不小于最小块；头部 = 块大小 | 1；`malloc(3)->8/0x9` 等],
  [9.14], [合并四种情况：前/后分配位查前块脚部、后块头部；合并后同时更新头脚；情况 3/4 返回前块 bp；$O(1)$],
  [9.15], [边界标记增加空闲块开销；显式链表仅空闲块存 pred/succ；LIFO 插入 $O(1)$ 碎片多，地址有序需搜索碎片少],
  [9.16], [分离链表按大小类；分配从合适类向更大类找，找不到才 sbrk；首次适配近似最佳适配；极端每块一类 = 最佳适配],
  [9.17], [标记-清除：内存图可达性，根 = 寄存器/栈/全局；mark 递归 DFS，sweep 扫全部块；不移动块；C 保守 GC 用范围检查 + 平衡树],
  [9.18], [七类内存错误：坏指针解引用、读未初始化、覆盖（分配错/off-by-one/gets/指针算术 `*size--`）、返回局部地址、double free、use-after-free、泄漏],
  [10.1], [一切皆文件；文本行 `\n`(0x0a)，Windows/HTTP `\r\n`；目录是链接数组含 `.`/`..`；绝对路径 `/` 开头],
  [10.2], [fd 0/1/2 = stdin/stdout/stderr；`open` 返回最小可用 fd；`read/write` 短读短写不是错误；$-1$ 错误；`EINTR` 重试],
  [10.3], [RIO 无缓冲 `rio_readn` 只在 EOF 短；`rio_writen` 不短；缓冲 `rio_readlineb/readnb` 用 `rio_t`；`readlineb` 含 `\n` 并补 `\0`；不与 `readn` 混用],
  [10.4], [`stat` 按路径、`fstat` 按 fd；`S_ISREG/S_ISDIR`；`st_mode & S_IRUSR`；目录用 `opendir/readdir/closedir`],
  [10.5], [三张表：fd 表（每进程）$->$ 打开文件表（共享，file pos/refcnt）$->$ v-node 表（stat 信息）],
  [10.6], [两次 open 同文件 = 两个打开文件项、独立偏移、共享 v-node；fork = 共享打开文件项（偏移共享，refcnt+1）；dup2 = 共享打开文件项；close 减 refcnt],
  [10.7], [`dup2(4,1)` 实现 stdout 重定向；`ls > foo` = open + dup2 + close；`fstatcheck 3 < foo` 报 EBADF 因 shell 重定向的是 0 且关闭临时 fd 3],
  [10.8], [`O_APPEND` 每次写前移到文件尾；普通 write 从当前共享偏移写；`dup` 共享偏移；`O_TRUNC` 清空],
  [10.9], [标准 I/O 有用户缓冲：换行/fflush/exit/return 刷出；不是异步信号安全；不适合套接字；不提供 stat 元数据],
  [10.10], [选型：磁盘/终端用 stdio；信号处理用 Unix I/O；网络套接字用 RIO；二进制文件不用 fgets/scanf/strlen/strcpy],
  [11.1], [SAN/LAN/WAN/internet/Internet；以太网段 hub 广播、网桥学习转发、路由器互连异构网络；协议 = 命名 + 交付；封装逐层加/剥首部],
  [11.2], [IP 32 位（IPv6 128），网络字节序大端；点分十进制；DNS 分布式数据库；localhost = 127.0.0.1；一域名多 IP、多域名一 IP],
  [11.3], [连接点对点/全双工/可靠；socket = 端点；套接字地址 IP:port；临时端口（客户端内核分配）vs 熟知端口（80/7/22/25）；连接由套接字对唯一标识],
  [11.4], [`sockaddr` 通用 vs `sockaddr_in` 需强转；`socket -> bind -> listen -> accept`（服务器）；`socket -> connect`（客户端）；listen 转监听套接字；accept 返回新 connfd],
  [11.5], [监听描述符 lifetime 全服务器；已连接描述符每连接一个；`accept` 前重置 `clientlen`；每轮 `close(connfd)`],
  [11.6], [`getaddrinfo` 返回 addrinfo 链表（含 socket 三参数与 ai_addr）；客户端遍历 socket+connect，服务器遍历 socket+bind；`freeaddrinfo`；`getnameinfo` 逆向],
  [11.7], [`open_clientfd` 用 `AI_NUMERICSERV|AI_ADDRCONFIG`；`open_listenfd` 用 `AI_PASSIVE|AI_ADDRCONFIG|AI_NUMERICSERV` + `SO_REUSEADDR` + `listen`],
  [11.8], [HTTP 请求行 `<method> <uri> <version>`，响应行 `<version> <code> <msg>`；行尾 `\r\n`，空行结束报头；200/301/404/403/501；GET/POST/HEAD/PUT/DELETE 等],
  [11.9], [HTTP/1.1 持久连接 `Connection: keep-alive`、必须 `Host`、`Transfer-Encoding: chunked`（十六进制块长 + 0 结束）、缓存；1.0 每事务新连接],
  [11.10], [Tiny：静态 `mmap` + `Rio_writen`；动态 `fork/execve` + `QUERY_STRING` + `dup2(fd,STDOUT)`；CGI 子进程输出 Content-length/Content-type；`Wait(NULL)` 阻塞顺序服务器],
  [11.11], [并发 httpserver：父 `close(connfd)`、子 `close(listenfd)`；`SIGCHLD` 循环 `waitpid(-1,NULL,WNOHANG)` + 保存 errno + `SA_RESTART`；忽略 `SIGPIPE`；403 目录穿越、404 不存在、501 非 GET；`stat` 拿 st_size/st_mtime],
  [12.1], [迭代服务器被慢客户端阻塞；TCP backlog 只缓冲连接不服务；三种并发范式：进程（私有地址空间）、事件（`select/epoll` 单线程共享地址空间）、线程（共享地址空间）],
  [12.2], [进程并发：父关 connfd、子关 listenfd（引用计数）；必须回收僵尸；事件驱动不能利用多核、编码复杂；线程 = 进程内多条控制流，共享代码/数据/堆/fd，私有栈/TID/寄存器],
  [12.3], [线程创建/回收约比进程快一倍；线程是对等池不是树；`pthread_create` 传堆参数或按值转 `(void*)(long)i`，不传循环变量地址；`pthread_detach` 自动回收；`exit` 杀进程、`pthread_exit` 杀线程],
  [12.4], [共享变量定义：多线程引用某一实例；全局 1 个、局部自动每线程 1 个、局部 static 1 个；操作上线程可互相读栈（通过指针，如 `msgs`）],
  [12.5], [`cnt++` 编译为 L/U/S 三步非原子；临界区 = 访问共享变量的指令段；进度图轨迹；不安全区域 = 两临界区重叠；安全 当且仅当 不进入不安全区；正确 当且仅当 安全],
  [12.6], [信号量 P/V 原子；$s>=0$ 不变量；P 在 s=0 阻塞而非变负；二元信号量 = mutex；禁止区包住不安全区；`goodcnt` 慢但正确],
  [12.7], [生产者-消费者：`mutex`=1、`slots`=n、`items`=0；先 P 资源信号量再 P mutex（反之死锁）；V 顺序无碍；`sbuf` 环形队列 front/rear 取模],
  [12.8], [读者-写者第一类读者优先：第一个读者 P(w)、最后读者 V(w)；写者直接 P(w)；可能写者饥饿；第二类写者优先可能读者饥饿；加强读者优先要记录 readwait/writewait/writing],
  [12.9], [预线程化：主线程 accept 后 `sbuf_insert`，工作线程 `sbuf_remove` 后 echo/close；`echo_cnt` 用 `pthread_once` 初始化 + P/V 保护 `byte_cnt`；线程安全不可重入],
  [12.10], [线程安全四类：1 共享变量未保护（P/V）；2 跨调用状态（改可重入，rand_r）；3 返回静态变量指针（调用者缓冲或 lock-and-copy）；4 调用不安全函数；可重入 $subset$ 线程安全、无同步],
  [12.11], [RIO 可重入（状态在 rio_t）；`echo_cnt` 线程安全不可重入；`ctime_ts`/gethostbyname_ts 加锁复制需要深拷贝并让调用者释放；库函数 `_r` 版本],
  [12.12], [race.c 传 `&i` 导致线程读到同一循环变量；修复每次 malloc 独立副本；`fork`/pthread 传参都要注意生命周期],
  [12.13], [死锁：等待环；两线程相反顺序加锁；统一加锁顺序可避免；释放顺序无关；12.29 无死锁（等待无环）；12.30 锁顺序成环且无法靠编号全序解决，需改申请顺序],
  [12.14], [加速比 $S_p=T_1/T_p$，效率 $E_p=S_p/p$；绝对 vs 相对加速比；Amdahl $T_k = p T/k + (1-p)T$，$T_oo=(1-p)T$；串行部分 $1/(1-p)$ 封顶],
  [12.15], [psum-mutex 越并越慢（锁竞争）；psum-array 无锁仍慢（每元素内存）；psum-local 寄存器累加最快；超核数效率下降；伪共享用 `aligned(64)`；循环顺序影响缓存],
  [12.16], [并行快排：小分区串行阈值；顶层 partition 串行瓶颈（Amdahl）；内层循环要同步自由；实测最佳 6.84X],
  [12.17], [顺序一致性：各线程程序序保持、线程间任意交错；不可能输出反映因果环；非一致 write-back 缓存可导致读到旧值；snoopy 协议 I/S/E 保证一致性],
)

== 附录 E　考前 30 分钟速记

#method("每章“看到题先写什么”")[
  + #strong[链接]：先画“源文件 $->$ .o $->$ 链接器 $->$ 可执行”；标强弱符号；重定位先写 `refaddr = ADDR(s)+r.offset`，再 `S+A-refaddr`，最后反验下一条指令地址。
  + #strong[ECF]：先画进程图（父子各一条分支、每条语句一个顶点）；标 `fork` 返回两次、谁 `exit` 谁继续；信号题先写 `pnb = pending & ~blocked`，再查“是否排队/阻塞/处理函数安全/竞争窗口”。
  + #strong[虚拟内存]：先写 $N=2^n, M=2^m, P=2^p$，拆 VPN/VPO、TLBI/TLBT、PPN/PPO、CO/CI/CT；malloc 题先写 `asize = align_up(size+4,8)` 与 `头部=size|1`，合并先判前后分配位。
  + #strong[系统 I/O]：先画三张表（fd 表 $->$ 打开文件表 $->$ v-node）；标“共享打开文件项 = 共享偏移”；`dup2` 复制 fd 表项；检查短读、`O_APPEND`、refcnt。
  + #strong[网络]：先写客户端/服务器调用顺序：服务器 `getaddrinfo->socket->bind->listen->accept`，客户端 `getaddrinfo->socket->connect`；HTTP 先写请求行/响应行、`\r\n` 与空行；Tiny 静态 `mmap`、动态 `fork+QUERY_STRING+dup2`。
  + #strong[并发]：先标共享变量（全局/static/通过指针的栈）；临界区用 `P(mutex)/V(mutex)`；资源计数信号量先 P 再 P mutex；死锁画等待图/进度图；性能题写 $S_p=T_1/T_p$、$E_p=S_p/p$、Amdahl。
]

#note("开考前自问 12 句")[
  ① `.bss` 占文件空间吗？② `R_X86_64_PC32` 的 addend 是多少？③ `fork` 后哪些共享？④ 僵尸和孤儿谁是谁？⑤ 信号排队吗？⑥ PTE 有效位 0 意味着什么？⑦ VPO 和 PPO 什么关系？⑧ `fork` 后文件偏移共享吗？⑨ `dup2(4,1)` 做了什么？⑩ HTTP/1.1 必须带什么头？⑪ 信号量初值怎么定？⑫ 加速比和效率公式？
]

== 附录 F　复习路线与实验索引

#method("建议复习路线（按 3 天/6 个半天）")[
  + #strong[第 1 半天：第 7 章]：读 ch7 的 ELF 节表、强弱符号规则、重定位算法；手算 7.12 与实验二两个重定位；做 7.6/7.8/7.10。重点：#hl[符号表与重定位计算]。
  + #strong[第 2 半天：第 8 章]：亲手写 fork2/4/5 的进程图并数输出；背信号 G0–G5、`procmask2` 与 `sigsuspend`；做 8.11–8.18、8.23；记 `execve` 栈布局与 `waitpid` 宏。
  + #strong[第 3 半天：第 9 章上半]：地址翻译八步，做课件 0x03D4/0x0020 与作业 9.11–9.13；画一遍 Core i7 四级页表；理解 COW 与 fork/execve/mmap。
  + #strong[第 4 半天：第 9 章下半]：默写隐式链表宏、四种合并情况、`find_fit/place/coalesce`；对比显式/分离链表；做 9.15/9.16/9.19；复习七类内存错误。
  + #strong[第 5 半天：第 10–11 章]：画三张表，做 ffiles1/2/3、10.6–10.10；背 socket 调用顺序、`getaddrinfo`、HTTP 报文格式、Tiny 静态/动态流程；看实验 httpserver 的 403/404/501、SIGCHLD、SIGPIPE。
  + #strong[第 6 半天：第 12 章 + 模拟卷]：默写 `badcnt` 进度图、`sbuf` 三个信号量、读者-写者、`echo_cnt`、四种线程不安全、死锁加锁顺序、psum 性能表与 Amdahl；限时做模拟卷 A/B 并对照评分点。
]

#note("六个实验与本章对应")[
  + #strong[实验一 链接]：nm/readelf/objdump 看 ELF 与符号；手工重定位与 calc.py；静态库按需提取（multvec 不链入）；`dlopen/dlsym` 运行时加载；`ldd` 对比；mylib 静态库打包器（ar 魔数 `!<arch>\n`、60 字节 ar_hdr、`/` 符号索引表、`-t/-x/-s`）。对应 ch7 与 7.6–7.13。
  + #strong[实验二 异常控制流]：msh 迷你 shell：`fork/execvp`、`&` 后台、`setpgid` 进程组、`SIGCHLD` 循环 `waitpid(WNOHANG|WUNTRACED)` 防僵尸、`sigaction(SA_RESTART)`、`waitfg` 用 `sigsuspend` 省 CPU、Ctrl-C 只杀前台进程组、`timeout <sec>` 用 `alarm + SIGALRM + sigsetjmp/siglongjmp + write + kill(-pid,SIGKILL)`。对应 ch8。
  + #strong[实验三 虚拟内存]：malloclab：隐式空闲链表 + 边界标记 + 首次适配 + 立即合并；mm_init 序言/结尾块；`find_fit/place/coalesce`；`mm_check` 一致性检查；256 槽 5000 次随机压力测试无重叠、释放全部后零泄漏（堆 92KB、峰值负载 78.5KB）。对应 ch9。
  + #strong[实验四 系统级 I/O]：kilo 源码阅读（termios 原始模式、abuf 追加缓冲、一次 write 刷屏、open/ftruncate/write 保存文件）与 10.6–10.10 描述符题。对应 ch10。
  + #strong[实验五 网络编程]：并发 HTTP 静态服务器：`fork` 并发、父子关闭 fd、403/404/501、`stat` 大小与 mtime、`SIGCHLD` 异步回收、`SIGPIPE` 忽略、8KB 分块传输；并发测试慢下载时另请求 0.001291s 返回、200 请求后 fd 仍为 4、零僵尸。对应 ch11。
  + #strong[实验六 并发编程]：psum-mutex/array/local 与矩阵乘法按行划分；4 vCPU 上 local 4 线程 `S=3.28 / E=0.82`；矩阵乘 4 线程 `S=3.3–3.75`、`E=0.83–0.94`；伪共享对齐 64B、循环顺序（$j$ 外 $k$ 内）使 2048 阶单线程从 64.6s 降到 3.45s。对应 ch12。
]

== 附录 G　术语中英对照

#table(
  columns: (1.15fr, 1.15fr, 1.15fr, 1.15fr),
  align: (left, left, left, left),
  stroke: 0.35pt + rgb("#C9D3E0"),
  table.header([中文], [English], [中文], [English]),
  [可重定位目标文件], [relocatable object file], [符号解析], [symbol resolution],
  [重定位], [relocation], [强/弱符号], [strong/weak symbol],
  [静态库 / 归档], [static library / archive], [共享库], [shared library / `.so`],
  [库打桩], [library interpositioning], [位置无关代码], [position-independent code],
  [异常控制流], [exceptional control flow], [中断/陷阱/故障/终止], [interrupt/trap/fault/abort],
  [上下文切换], [context switch], [逻辑控制流], [logical control flow],
  [僵尸进程 / 孤儿进程], [zombie / orphan], [回收], [reap],
  [未决 / 阻塞信号], [pending / blocked signal], [信号处理程序], [signal handler],
  [异步信号安全], [async-signal-safe], [非本地跳转], [nonlocal jump],
  [虚拟内存], [virtual memory], [页表条目], [page table entry (PTE)],
  [地址翻译], [address translation], [快表], [translation lookaside buffer (TLB)],
  [缺页], [page fault], [按需调页], [demand paging],
  [写时复制], [copy-on-write (COW)], [内存映射], [memory mapping],
  [内部/外部碎片], [internal/external fragmentation], [隐式/显式空闲链表], [implicit/explicit free list],
  [边界标记], [boundary tag], [分离空闲链表], [segregated free list],
  [垃圾收集], [garbage collection], [标记-清除], [mark-and-sweep],
  [文件描述符], [file descriptor], [打开文件表], [open file table],
  [重定向], [redirection], [短读/短写], [short count],
  [客户端-服务器], [client-server], [套接字], [socket],
  [域名系统], [Domain Naming System (DNS)], [临时端口/熟知端口], [ephemeral/well-known port],
  [并发], [concurrency], [并行], [parallelism],
  [竞争条件], [race condition], [临界区], [critical section],
  [进度图], [progress graph], [信号量], [semaphore],
  [互斥锁], [mutex], [死锁], [deadlock],
  [生产者-消费者], [producer-consumer], [读者-写者], [readers-writers],
  [线程安全], [thread-safe], [可重入], [reentrant],
  [加速比 / 效率], [speedup / efficiency], [顺序一致性], [sequential consistency],
)
