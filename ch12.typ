#import "template.typ": *

= 第 12 章 并发编程 <ch12>

#chhead(
  [如何同时服务/计算多个任务？共享数据如何保护，死锁如何避免，并行如何真正提速？],
  [并发范式（进程/事件/线程）$->$ 线程共享模型 $->$ #hl[竞争]（L/U/S 临界区）$->$ #hl[信号量互斥]（P/V、禁止区）$->$ 经典问题（生产者-消费者 `sbuf`、读者-写者、预线程化）$->$ 线程安全/可重入 $->$ 死锁（锁顺序）$->$ #hl[TLP]：psum、加速比/效率、Amdahl、内存一致性],
  [三种并发服务器对比、线程私有/共享、Pthreads API、共享变量判定、信号量 P/V 与不变量 $s>=0$、`sbuf` 三个信号量、读者-写者 `readcnt`、线程安全四类、死锁四条件/锁顺序、`S_p=T_1/T_p`/`E_p=S_p/p`/Amdahl、顺序一致],
  [进度图安全/不安全轨迹、`badcnt` 最终值、`sbuf` 初值与交错、`readcnt` 首进末出、`psum` 加速比/效率、Amdahl 计算、死锁判断（12.29/12.30）],
  [解释为什么 `sbuf` 先 P 资源再 P mutex、为什么 `psum-mutex` 越并越慢、为什么信号不排队/锁顺序消除死锁、为什么 `echo_cnt` 线程安全不可重入],
  [事件驱动 select/epoll、预线程化服务器、`pthread_once`、加锁-复制 `gethostbyname_ts`、伪共享/内存带宽、snoopy 缓存 I/S/E],
  [第 7 章符号/链接、第 8 章 fork/信号、第 9 章堆/缓存、第 10 章 RIO/fd、第 11 章并发服务器]
)

#thm("一句话结论")[
  迭代服务器被慢客户端阻塞（TCP backlog 只缓冲连接不服务）$->$ 三种并发：#hl[进程]（私有地址空间、fork、IPC 共享难、开销大）、#hl[事件]（单线程单地址空间、`select/epoll` 非阻塞、无上下文切换、编程复杂且不能利用多核）、#hl[线程]（同一进程内多线程、共享代码/数据/堆/fd、私有栈/TID/寄存器、开销中、共享变量是难点）。
]




== 12.1 并发服务器：为什么需要并发

=== 迭代服务器的根本缺陷

#note("迭代服务器：一个连接卡住所有人")[
  迭代服务器一次只处理一个请求：客户端 1 连上后若用户迟迟不输入数据（“出去吃午饭”），服务器阻塞在 `read`/`rio_readlineb` 等客户端 1 的数据；此时客户端 2 调用 `connect` 仍然可以返回（服务器内核的 TCP 管理器把连接请求放在 #hl[TCP 监听 backlog] 队列里），客户端 2 调用 `rio_writen` 也能返回（服务器内核缓冲区先缓存输入数据），但客户端 2 调用 `rio_readlineb` 会一直阻塞——因为服务器从没 `accept` 它、更不会回复。\
  #strong[解决]：#hl[并发服务器（concurrent server）]用多个并发逻辑流同时服务多个客户端。
]

#table(
  columns: (1.0fr, 1.35fr, 1.2fr, 1.55fr),
  align: (left, left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([方案], [如何交错多个流], [地址空间], [本质]),
  [基于进程（process-based）], [内核自动交错多个逻辑流], [每个流私有地址空间], [纯进程 + IPC],
  [事件驱动（event-based）], [程序员手动交错（I/O 多路复用 `select/epoll`）], [所有流共享同一地址空间], [单线程 + 状态机],
  [基于线程（thread-based）], [内核自动交错多个逻辑流], [每个流共享同一地址空间], [进程并发与事件并发的混合体],
)

=== 基于进程的并发服务器

#example("进程式并发 echo 服务器（echoserverp.c）")[
  #strong[题目]：下列进程式并发 echo 服务器在 `Accept` 后 `Fork` 子进程：子进程 `Close(listenfd)`、调用 `echo(connfd)`、`Close(connfd)` 后 `exit(0)`；父进程 `Close(connfd)`，并注册 `SIGCHLD` 处理函数。说明父子进程各持有哪些套接字描述符、为什么子进程要关 `listenfd`、父进程要关 `connfd`（结合 `refcnt`），若任一不关会有什么后果；`sigchld_handler` 如何避免僵尸。

  ```c
  int main(int argc, char **argv) {
      int listenfd, connfd; socklen_t clientlen;
      struct sockaddr_storage clientaddr;
      Signal(SIGCHLD, sigchld_handler);          /* 回收子进程 */
      listenfd = Open_listenfd(argv[1]);
      while (1) {
          clientlen = sizeof(struct sockaddr_storage);
          connfd = Accept(listenfd, (SA *)&clientaddr, &clientlen);
          if (Fork() == 0) {                     /* 子进程服务客户端 */
              Close(listenfd);                   /* 子进程关闭监听套接字 */
              echo(connfd);
              Close(connfd);                     /* 子进程关闭连接 */
              exit(0);
          }
          Close(connfd);                         /* 父进程关闭已连接描述符（重要！） */
      }
  }
  void sigchld_handler(int sig) {
      while (waitpid(-1, 0, WNOHANG) > 0)        /* 回收所有僵尸子进程 */
          ;
      return;
  }
  ```
  说明：每个客户端由独立的子进程处理，子进程之间没有共享状态。#key[fork 后父子都持有 `listenfd` 与 `connfd` 的副本]：父进程必须关闭 `connfd`（否则连接项的引用计数不降到 0，连接资源泄漏）；子进程应关闭 `listenfd`（否则监听端口的引用一直存在，服务器关闭后端口仍被占）。`accept` 返回后 `refcnt(connfd)=2`，父 close 后为 1，子 close 后为 0，TCP 连接才真正关闭。\
  #strong[优缺点]：\
  $+$ 能并发处理多个连接；共享模型清晰（描述符不共享，文件表共享，全局变量不共享）；简单直接。\
  $-$ 进程控制开销大；进程间共享数据困难（需要 IPC：FIFO/命名管道、System V 共享内存与信号量等）；必须回收僵尸子进程，否则内存泄漏直到内核资源耗尽。
]

=== 基于事件的并发服务器

#method("事件驱动服务器：I/O 多路复用")[
  + 服务器维护一组活跃连接（`connfd` 数组，如用 `-1` 表示空槽）。
  + 循环：用 `select` 或 `epoll` 检测哪些描述符（`listenfd` 或 `connfd`）有#hl[待处理输入]；这些“有输入到达”就是一个#hl[事件]。
  + 若 `listenfd` 可读 $->$ `accept` 新连接，把返回的 `connfd` 加入数组。
  + 对每个有输入的 `connfd` 进行非阻塞的读写服务（不能阻塞在某个连接上，否则整个单线程被卡住）。
  + 优缺点：#hl[单逻辑控制流、单地址空间]、可单步调试、无线程/进程控制开销；是高性能 Web 服务器/搜索引擎的选择（Node.js、nginx、Tornado）；缺点是#key[编码显著更复杂]、难以细粒度并发（如处理不完整的 HTTP 请求头需保存状态）、#key[不能利用多核]（单线程）。
]

=== 基于线程的并发服务器

#defn("线程（Thread）")[
  传统进程 $=$ 进程上下文 + 代码/数据/栈。另一种视角：进程 $=$ #hl[线程] + 代码/数据 + 内核上下文。一个进程可以关联#hl[多个线程]：每个线程有自己的#hl[逻辑控制流]（可并发）、自己的#hl[线程上下文]（数据寄存器、条件码、栈指针 SP、程序计数器 PC）、自己的#hl[栈]（局部变量，但不受其他线程保护）、自己的#hl[线程 ID（TID）]；所有线程#hl[共享]同一份代码、数据、堆、共享库、打开的文件与信号处理函数、内核上下文（VM 结构、描述符表、`brk` 指针）。\
  线程组成一个#hl[对等线程池（pool of peers）]——不同于进程的树形父子层次；一个线程可以创建/取消/等待任何对等线程。
]

#note("并发线程与并行执行")[
  两个线程并发 当且仅当 它们的逻辑流在时间上重叠；否则顺序。单核处理器通过#hl[时间分片]模拟并行（同一时刻只有一个线程在跑）；多核处理器上不同线程可在不同核上#hl[真正并行]（如 3 个线程跑在 2 个核上）。线程与进程相比：创建/回收更快（Linux 约 20K 周期创建+回收一个进程，约 10K 或更少创建一个线程）；共享数据容易但容易出并发 bug。
]

#table(
  columns: (1.15fr, 2.15fr),
  align: (left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([Pthreads 函数], [作用]),
  [`pthread_create(&tid, attr, fn, arg)`], [创建新线程，执行 `fn(arg)`；`attr` 通常 NULL],
  [`pthread_join(tid, &retval)`], [等待目标线程终止并回收（可结合/joinable 线程必须 join 否则资源不释放）],
  [`pthread_self()`], [返回调用线程的 TID],
  [`pthread_exit(retval)`], [只终止当前线程（其他线程继续），进程在所有线程结束后退出],
  [`pthread_detach(tid)`], [把线程设为分离（detached）态，终止时自动回收资源],
  [`pthread_cancel(tid)`], [取消（请求终止）指定线程],
  [`pthread_once(&once, init)`], [保证初始化函数 `init` 在整个进程生命周期只执行一次（线程安全）],
  [`pthread_mutex_init/lock/unlock`], [互斥锁初始化/加锁/解锁（等价于二元信号量 P/V）],
  [`exit(0)` vs `return`], [`exit` 终止进程内所有线程；线程函数 `return` 只终止当前线程（`pthread_exit` 类似）],
)

#example("Pthreads “hello, world”（hello.c）")[
  #strong[题目]：下列 Pthreads 程序创建对等线程 `thread` 并执行 `Pthread_join(tid, NULL)`，线程例程打印 `Hello, world!` 后 `return NULL`。描述主线程与对等线程的执行顺序、`Pthread_join` 的作用；若把 `Pthread_join` 换成主线程直接 `exit(0)` 会输出什么、为什么；`pthread_exit(NULL)` 与 `exit(0)` 的区别是什么。

  ```c
  void *thread(void *vargp) {
      printf("Hello, world!\n");
      return NULL;
  }
  int main() {
      pthread_t tid;
      Pthread_create(&tid, NULL, thread, NULL);
      Pthread_join(tid, NULL);
      exit(0);
  }
  ```
  主线程创建对等线程后调用 `Pthread_join` 等待它结束；若主线程直接 `exit(0)`，整个进程（包括还没运行的对等线程）会被立刻终止——这正是习题 12.17 `hellobug.c` 没有输出的原因；把 `exit` 换成 `Pthread_join` 或 `Pthread_exit` 就正常（约 1 秒后打印）。
]

#example("线程式并发 echo 服务器（echoservert.c）")[
  #strong[题目]：下列线程式并发 echo 服务器每轮 `accept` 前用 `Malloc(sizeof(int))` 分配 `connfdp` 保存 `connfd`，并把指针作为参数传给 `Pthread_create`；线程例程先取出 `connfd`，`Pthread_detach(pthread_self())`、`Free(vargp)`、调用 `echo(connfd)`、`Close(connfd)`。说明为什么不能把主线程栈上的 `&connfd` 直接传给线程、线程默认是 joinable 还是 detached、为什么用 `detach` 以及为何要 `Free(vargp)`。

  ```c
  int main(int argc, char **argv) {
      int listenfd, *connfdp; socklen_t clientlen;
      struct sockaddr_storage clientaddr; pthread_t tid;
      listenfd = Open_listenfd(argv[1]);
      while (1) {
          clientlen = sizeof(struct sockaddr_storage);
          connfdp = Malloc(sizeof(int));                 /* 每个连接单独分配 */
          *connfdp = Accept(listenfd, (SA *)&clientaddr, &clientlen);
          Pthread_create(&tid, NULL, thread, connfdp);   /* 传堆上的 connfd 指针 */
      }
  }
  void *thread(void *vargp) {
      int connfd = *((int *)vargp);
      Pthread_detach(pthread_self());   /* 分离态：结束时自动回收，避免内存泄漏 */
      Free(vargp);                      /* 释放保存 connfd 的堆内存 */
      echo(connfd);
      Close(connfd);                    /* 关闭本连接的描述符（重要） */
      return NULL;
  }
  ```
  #key[为什么 `connfd` 要用 `Malloc` 而不是传主线程栈上变量的地址？] 因为主线程会马上进入下一轮 `accept`，覆盖同一个栈变量；若传 `&connfd`，多个线程读到的是同一个位置的值，产生竞争（经典 bug：所有线程服务同一个客户端）。#key[线程默认是可结合（joinable）的]：必须 `pthread_join` 才能回收资源；不 join 也不 detach 会泄漏线程资源（栈、描述符等）。`Pthread_detach(pthread_self())` 变为分离态，结束时由内核自动回收，主线程无需 join。也不能把主线程栈上的指针传给线程后就不管了。\
  #strong[优缺点]：$+$ 线程间共享数据结构容易（日志、缓存）、比进程高效；$-$ #key[无意的共享会引入微妙且难复现的错误]（难知道哪些数据共享/私有，测试很难暴露低概率的 race）。共享的便利既是线程最大优势也是最大弱点。
]

#method("三种并发方案总结对比（简答/选择必背）")[
  #table(
    columns: (0.9fr, 1.3fr, 1.3fr, 1.3fr),
    align: (left, left, left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([维度], [进程并发], [事件驱动], [线程并发]),
    [共享资源], [难（需 IPC）], [天然共享（同一地址空间）], [容易，甚至过于容易],
    [并发粒度/控制], [内核调度，粒度较粗], [程序员完全控制调度], [内核调度，控制少],
    [开销], [高（进程创建/切换）], [很低（无上下文切换）], [中（线程创建/切换）],
    [多核利用], [可以], [#key[不能]（单线程）], [可以],
    [调试], [较易（隔离好）], [可单步（单流）], [难（事件顺序不可重复）],
    [典型], [Apache prefork、Tiny 并发版], [nginx、Node.js], [Apache worker、预线程化服务器],
  )
]

== 12.2 共享变量、竞争条件与信号量

=== 共享变量的判定

#defn("共享变量（Shared Variable）")[
  变量 $x$ 是#hl[共享的] 当且仅当多个线程引用 $x$ 的#hl[某个实例]。需要回答三个问题：线程的内存模型是什么？变量的实例如何映射到内存？有多少线程可能引用每个实例？\
  #strong[线程内存模型]：概念上，每个线程有独立的线程上下文（TID、栈、栈指针、PC、条件码、通用寄存器）；所有线程共享进程其余部分（代码、数据、堆、共享库、打开的文件、已安装的信号处理函数）。#strong[#key[操作上并不严格隔离]]：寄存器值确实各自独立受保护，但#hl[任何线程都可以读写其他线程的栈]——概念模型与操作模型的差异是混乱与错误的根源。
]

#table(
  columns: (0.95fr, 0.9fr, 1.75fr),
  align: (left, center, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([变量类别], [实例数], [说明]),
  [全局变量（函数外声明）], [1 个], [整个虚拟内存中恰有一个实例（`.data`/`.bss`）],
  [局部自动变量（函数内无 `static`）], [每个线程 1 个], [每个线程栈上各有一份；线程间互不共享（除非取地址传给别的线程）],
  [局部静态变量（函数内 `static`）], [1 个], [整个虚拟内存中恰有一个实例（`.data`/`.bss`），所有线程共享],
)

#example("sharing.c：谁共享了谁？")[
  #strong[题目]：下列 `sharing.c` 中全局变量 `ptr` 指向主线程栈上的数组 `msgs[2]`；主线程循环两次 `Pthread_create(..., (void *)i)`；线程例程定义 `long myid = (long)vargp;`、`static int cnt = 0;`，并执行 `printf("[%ld]: %s (cnt=%d)\n", myid, ptr[myid], ++cnt)`。列出 `ptr`、`cnt`、`i.m`、`msgs.m`、`myid.p0`、`myid.p1` 各有多少实例、分别被主线程/对等线程 0/1 引用，并判断哪些变量是共享变量。

  ```c
  char **ptr;   /* 全局变量 */
  int main() {
      long i; pthread_t tid;
      char *msgs[2] = { "Hello from foo", "Hello from bar" };
      ptr = msgs;
      for (i = 0; i < 2; i++)
          Pthread_create(&tid, NULL, thread, (void *)i);
      Pthread_exit(NULL);
  }
  void *thread(void *vargp) {
      long myid = (long)vargp;
      static int cnt = 0;
      printf("[%ld]: %s (cnt=%d)\n", myid, ptr[myid], ++cnt);
      return NULL;
  }
  ```
  实例与引用表：#hl[`ptr`（1 个，全局）]：主线程写、两个对等线程读 $->$ 共享；#hl[`cnt`（1 个，局部 static）]：两个对等线程 `++cnt` $->$ 共享（且无同步，输出 1/2 顺序不定）；#hl[`msgs`（1 个，主线程栈上局部）]：主线程写，两个线程通过 `ptr` 间接读 $->$ 共享；#hl[`i.m`（主线程局部）]：只被主线程引用（但 `(void*)i` 按值传递，不是共享）；#hl[`myid.p0/myid.p1`]：各自线程栈上的局部变量，不共享。注意：`msgs` 是主线程栈上的数组，但线程通过全局 `ptr` 访问到了它——“局部变量天然私有”是错误直觉。
]

=== 竞争条件与进度图

#example("badcnt.c：不加同步的自增")[
  #strong[题目]：下列 `badcnt.c` 中两个线程各自循环 `niters` 次执行 `cnt++`（`volatile long cnt = 0`），主线程 `Pthread_join` 后检查 `cnt` 是否等于 `2*niters`。给出 `cnt++` 对应的 L/U/S 三条指令，说明为什么某些交错会使 `cnt` 小于 `2*niters`（举出具体交错或进度图区域），并写出 `./badcnt 10000` 可能的输出；指出临界区与不安全区域。

  ```c
  volatile long cnt = 0;                    /* 全局共享计数器 */
  void *thread(void *vargp) {
      long i, niters = *((long *)vargp);
      for (i = 0; i < niters; i++)
          cnt++;
      return NULL;
  }
  int main(int argc, char **argv) {
      long niters = atoi(argv[1]); pthread_t tid1, tid2;
      Pthread_create(&tid1, NULL, thread, &niters);
      Pthread_create(&tid2, NULL, thread, &niters);
      Pthread_join(tid1, NULL); Pthread_join(tid2, NULL);
      if (cnt != 2 * niters) printf("BOOM! cnt=%ld\n", cnt);
      else printf("OK cnt=%ld\n", cnt);
      exit(0);
  }
  ```
  运行 `./badcnt 10000` 有时 `OK cnt=20000`，有时 `BOOM! cnt=13051`（或其他小于 20000 的值）。原因：`cnt++` 不是原子操作，被编译成三条指令：
  ```asm
  movq cnt(%rip), %rdx   # L: 加载 cnt 到寄存器
  addq 1, %rdx           # U: 寄存器加 1（汇编立即数前缀从略）
  movq %rdx, cnt(%rip)   # S: 写回 cnt
  ```
  每个线程循环中的临界区是 `L_i, U_i, S_i`（相对共享变量 `cnt` 的#hl[临界区]）。若两个线程的临界区交错（例如 T1 读完 0 后 T2 也读 0，各自加 1 写回，最终 cnt=1 而不是 2），就丢失更新。
]

#defn("进度图（Progress Graph）")[
  把两个并发线程的离散执行状态画成二维坐标：横轴是线程 1 的指令顺序 $H_1, L_1, U_1, S_1, T_1$，纵轴是线程 2 的指令顺序 $H_2, L_2, U_2, S_2, T_2$；每个点 $(I_1, I_2)$ 表示“线程 1 已完成到 $I_1$、线程 2 已完成到 $I_2$”的执行状态。\
  #strong[轨迹（trajectory）]：从 $(H_1,H_2)$ 到 $(T_1,T_2)$ 的一串合法状态转移（每次只能让一个线程前进一步）——代表一种可能的并发执行。例 `H1,L1,U1,H2,L2,S1,T1,U2,S2,T2`。\
  #strong[临界区与不安全区域]：$L, U, S$ 组成相对 `cnt` 的临界区；两线程临界区#hl[重叠]的状态集合构成#hl[不安全区域（unsafe region）]（矩形 $[L_1,S_1] times [L_2,S_2]$ 的内部及边界重叠处）。\
  #strong[安全与正确]：一条轨迹#hl[安全（safe）] 当且仅当 它从不进入不安全区域；对 `cnt` 而言，轨迹#hl[正确] 当且仅当 它安全。互斥（mutual exclusion）就是保证任何轨迹都不进入不安全区域——经典解是#hl[信号量（Dijkstra）]，其他还有 mutex/条件变量、管程（monitor）。
]

#example("判断轨迹安全/不安全（作业 12.18）")[
  #strong[题目]：用进度图判断下列三条轨迹对 `cnt` 是否安全（临界区为 `[L_i,S_i]`，禁止区 `[L_1,S_1] times [L_2,S_2]`）：A. `H2,L2,U2,H1,L1,S2,U1,S1,T1,T2`；B. `H2,H1,L1,U1,S1,L2,T1,U2,S2,T2`；C. `H1,L1,H2,L2,U2,S2,U1,S1,T1,T2`。分别说明是否进入不安全区域及最终 `cnt`。
  A. `H2,L2,U2,H1,L1,S2,U1,S1,T1,T2`：T2 在 L2..S2 期间，T1 进入 L1..S1（第 5 步 `L1` 后二者都在临界区）$->$ #key[不安全]（丢失一次更新，cnt 最终 1）。\
  B. `H2,H1,L1,U1,S1,L2,T1,U2,S2,T2`：T1 完成整个 L1U1S1 后 T2 才 `L2`；轨迹仅在角点 $(S_1,L_2)$ 相切，临界区首尾相接不重叠 $->$ #hl[安全]（cnt=2）。\
  C. `H1,L1,H2,L2,U2,S2,U1,S1,T1,T2`：T1 在 L1 后停留，T2 完整执行 L2..S2 嵌入 T1 临界区内 $->$ #key[不安全]。
]

=== 信号量与互斥

#defn("信号量（Semaphore）")[
  信号量是非负全局整数同步变量，只能由两种#hl[原子操作]修改（Dijkstra 提出）：
  + #strong[P(s)（wait / 减）]：若 $s != 0$，则 $s <- s-1$ 并立即返回；若 $s = 0$，挂起当前线程直到 $s$ 变为非零（被某个 V 唤醒），被重启后完成 $s <- s-1$ 并返回。“测试并减一”是#hl[原子不可分]的。
  + #strong[V(s)（signal / 加）]：$s <- s+1$（原子）；若有线程阻塞在 P 等 $s$ 非零，唤醒其中#hl[恰好一个]，该线程完成其 P（减一）。
  #hl[信号量不变量：$s >= 0$]（任何时候都不能为负）。
  #strong[术语]：二元信号量（值只取 0/1）；互斥量（mutex）＝用于互斥的二元信号量；P＝加锁（locking），V＝解锁/释放（unlocking）；持有锁＝已 P 未 V；计数信号量＝统计一组可用资源数量。Pthreads：`sem_init(sem_t *s, 0, unsigned int val)`、`sem_wait`（P）、`sem_post`（V）；CS:APP 包装 `P(s)`/`V(s)`。
]

#example("用互斥锁修复 badcnt（goodcnt.c）")[
  #strong[题目]：下列 `goodcnt.c` 定义 `sem_t mutex` 并 `Sem_init(&mutex, 0, 1)`，每个线程循环 `P(&mutex); cnt++; V(&mutex);`。说明两个线程各执行 10000 次后 `cnt` 是否一定等于 20000、为什么该版本比 `badcnt` 慢几个数量级；从进度图角度解释 $s >= 0$ 的禁止区域如何包住不安全区域，保证任何轨迹安全。

  ```c
  volatile long cnt = 0;          /* 共享计数器 */
  sem_t mutex;                    /* 保护 cnt 的信号量 */
  Sem_init(&mutex, 0, 1);         /* 初值 1 */
  void *thread(void *vargp) {
      long i, niters = *((long *)vargp);
      for (i = 0; i < niters; i++) {
          P(&mutex);
          cnt++;
          V(&mutex);
      }
      return NULL;
  }
  ```
  每轮把临界区 `cnt++` 用 `P(mutex)`/`V(mutex)` 包住，两个线程不可能同时处于临界区；`./goodcnt 10000` 稳定输出 `OK cnt=20000`。代价是比 badcnt 慢几个数量级（每次循环两次原子操作 + 可能的线程切换）。\
  #strong[为什么互斥锁有效（进度图）]：把 `P(mutex)` 放在临界区前、`V(mutex)` 放在临界区后，信号量不变量 $s>=0$ 在进度图上制造了一块#hl[禁止区域（forbidden region）]，它完全包住了不安全区域；任何合法轨迹都不能进入禁止区域（否则 $s$ 会变成 $-1$），所以不会进入不安全区域。互斥锁把“不安全矩形”包进更大的“禁止矩形”。
]

#method("信号量使用模板（三步）")[
  + 为每组共享变量关联#hl[唯一一个互斥信号量]，初值 1。
  + 每次访问共享变量（临界区）前 `P(mutex)`，访问后立刻 `V(mutex)`；临界区尽量小（只包共享访问，不包耗时 I/O/计算）。
  + 检查：所有路径（包括错误返回、`continue/break`）是否都配对 V？是否可能嵌套不同锁导致死锁？是否用计数信号量协调资源数量？
]

== 12.3 同步进阶：生产者-消费者、读者-写者与预线程化

=== 生产者-消费者（有限缓冲）

#defn("生产者-消费者问题")[
  生产者线程等待#hl[空槽]，把物品放入共享缓冲区，然后通知消费者；消费者等待#hl[物品]，从缓冲区取出，然后通知生产者。例子：多媒体处理（生产者产生 MPEG 帧、消费者渲染）、事件驱动 GUI（生产者检测鼠标/键盘事件入缓冲，消费者取事件重绘）。$n$ 槽缓冲区（`sbuf`）需要#hl[一个互斥锁和两个计数信号量]：
  + `mutex`：互斥访问缓冲区（初值 1）；
  + `slots`：统计可用空槽数（初值 $n$）；
  + `items`：统计可用物品数（初值 0）。
]

#example("`sbuf` 包（sbuf.h / sbuf.c）")[
  #strong[题目]：下列 `sbuf` 包用环形数组 `buf[0..n-1]`、`front/rear` 和三个信号量 `mutex`、`slots`、`items` 实现有界缓冲区：`sbuf_insert` 执行 `P(&sp->slots); P(&sp->mutex); ...; V(&sp->mutex); V(&sp->items);`，`sbuf_remove` 执行 `P(&sp->items); P(&sp->mutex); ...; V(&sp->mutex); V(&sp->slots);`。写出 `sbuf_init(&sp, n)` 中三个信号量的初值；解释若把 `sbuf_insert` 改成先 `P(&mutex)` 再 `P(&slots)` 为什么会死锁；交换两个 V 的顺序是否影响正确性？

  ```c
  typedef struct {
      int *buf;       /* 缓冲区数组 */
      int n;          /* 槽数上限 */
      int front;      /* buf[(front+1)%n] 是第一个物品 */
      int rear;       /* buf[rear%n] 是最后一个物品 */
      sem_t mutex;    /* 保护对 buf 的访问 */
      sem_t slots;    /* 可用空槽数 */
      sem_t items;    /* 可用物品数 */
  } sbuf_t;

  void sbuf_init(sbuf_t *sp, int n) {
      sp->buf = Calloc(n, sizeof(int));
      sp->n = n;
      sp->front = sp->rear = 0;          /* 空缓冲：front == rear */
      Sem_init(&sp->mutex, 0, 1);
      Sem_init(&sp->slots, 0, n);        /* 初始 n 个空槽 */
      Sem_init(&sp->items, 0, 0);        /* 初始 0 个物品 */
  }
  void sbuf_deinit(sbuf_t *sp) { Free(sp->buf); }

  void sbuf_insert(sbuf_t *sp, int item) {
      P(&sp->slots);                     /* 等待空槽 */
      P(&sp->mutex);                     /* 加锁 */
      sp->buf[(++sp->rear) % (sp->n)] = item;
      V(&sp->mutex);                     /* 解锁 */
      V(&sp->items);                     /* 通知有物品 */
  }
  int sbuf_remove(sbuf_t *sp) {
      int item;
      P(&sp->items);                     /* 等待物品 */
      P(&sp->mutex);                     /* 加锁 */
      item = sp->buf[(++sp->front) % (sp->n)];
      V(&sp->mutex);                     /* 解锁 */
      V(&sp->slots);                     /* 通知有空槽 */
      return item;
  }
  ```
  #key[P 的顺序不能反]：必须先 `P(slots)`/`P(items)`（资源计数信号量）再 `P(mutex)`。若先锁 mutex 再等 slots：缓冲区满时，生产者持有 mutex 阻塞在 `P(slots)`；消费者要消费需要先 `P(mutex)`，但锁被生产者拿着 $->$ #key[死锁]。V 的顺序无碍（先解锁再通知，或先通知再解锁，都可）。`front/rear` 用取模实现循环队列；`++` 先加再取下标，配合初始 0 使第一个元素放在位置 1？注意这里前后自增是为了空/满判断（`front==rear` 为空；`rear++` 后取模访问），按代码理解即可。
]

=== 读者-写者问题

#note("问题与两个变体")[
  读者只读对象；写者修改对象；写者必须#hl[独占]访问；不限数量读者可同时访问。现实例子：在线订票系统、多线程缓存 Web 代理。\
  + #strong[第一类读者-写者（读者优先）]：只要没有写者已经获准使用对象，读者就不应等待；一个读者在等待的写者之后到达，仍然#hl[优先于写者]（插队）。\
  + #strong[第二类读者-写者（写者优先）]：一旦写者准备好写，就尽快执行；写者之后到达的读者必须等待（即使写者也在等）。\
  两类都可能#hl[饥饿（starvation）]（某线程无限期等待）。
]

#example("第一类读者-写者解答（rw1.c）")[
  #strong[题目]：下列第一类读者-写者程序：读者执行 `P(&mutex); readcnt++; if(readcnt==1) P(&w); V(&mutex);` 后读，再 `P(&mutex); readcnt--; if(readcnt==0) V(&w); V(&mutex);`；写者执行 `P(&w);` 后写，再 `V(&w)`。初值 `readcnt=0, mutex=1, w=1`。说明多个读者为何能并发读、写者如何与所有读者互斥、第一个读者和最后一个读者分别做什么；为什么写者可能饥饿，若要改为强读者优先需增加哪些状态变量。

  ```c
  int readcnt;            /* 当前读者数，初值 0 */
  sem_t mutex, w;         /* 初值都为 1：mutex 保护 readcnt，w 保护对象/写者互斥 */
  void reader(void) {
      while (1) {
          P(&mutex);
          readcnt++;
          if (readcnt == 1)       /* 第一个进入的读者 */
              P(&w);              /* 抢到写者锁，阻止写者 */
          V(&mutex);
          /* 临界区：读取对象 */
          P(&mutex);
          readcnt--;
          if (readcnt == 0)       /* 最后一个离开的读者 */
              V(&w);              /* 释放写者锁 */
          V(&mutex);
      }
  }
  void writer(void) {
      while (1) {
          P(&w);
          /* 临界区：写对象 */
          V(&w);
      }
  }
  ```
  #strong[设计要点]：多个读者可同时读，靠 `readcnt` 计数；第一个读者锁住 `w`，最后一个读者释放 `w`；写者直接 `P(w)`。#key[变量 `w` 上的等待队列里既有写者也有新到的读者]：若一个读者在写者等待时到达，它执行 `P(mutex)`、`readcnt++`（若此前 readcnt=0，还会 `P(w)` 阻塞）；当最后一个读者 `V(w)` 时，#hl[可能唤醒的是等待的读者而不是写者]（读者优先）。饥饿：写者可能被源源不断的读者饿死；写者优先会有读者饥饿。\
  #strong[作业 12.19]：要更强读者优先——写者退出时只要有读者在等待就总唤醒读者。需显式记录 `readwait`、`writewait`、`writing`，写者取锁条件 `writing || readcnt>0 || readwait>0`，写者退出时若 `readwait>0` 一次性唤醒全部等待读者；实测写者被饿死（读 14 万次，写 0 次），说明公平性问题。
]

=== 预线程化并发服务器

#example("预线程化 echo 服务器（echoservert_pre.c + echo_cnt.c）")[
  #strong[题目]：下列预线程化 echo 服务器：主线程 `sbuf_init(&sbuf, SBUFSIZE)` 后预先创建 `NTHREADS` 个工作线程，每个线程 `Pthread_detach(pthread_self())` 后循环 `connfd = sbuf_remove(&sbuf); echo_cnt(connfd); Close(connfd);`；主线程循环 `Accept` 后 `sbuf_insert(&sbuf, connfd)`。`echo_cnt` 使用 `static int byte_cnt`、`static sem_t mutex` 并由 `Pthread_once(&once, init_echo_cnt)` 初始化。说明主线程与工作线程构成什么模型、`Pthread_once` 的作用、`echo_cnt` 是否线程安全、是否可重入及原因。

  ```c
  sbuf_t sbuf;                     /* 共享的已连接描述符缓冲区 */
  void *thread(void *vargp) {
      Pthread_detach(pthread_self());
      while (1) {
          int connfd = sbuf_remove(&sbuf);   /* 从缓冲区取 connfd */
          echo_cnt(connfd);                  /* 服务客户端 */
          Close(connfd);
      }
  }
  int main(int argc, char **argv) {
      int listenfd, connfd; socklen_t clientlen;
      struct sockaddr_storage clientaddr; pthread_t tid;
      listenfd = Open_listenfd(argv[1]);
      sbuf_init(&sbuf, SBUFSIZE);
      for (int i = 0; i < NTHREADS; i++)      /* 预先创建工作线程池 */
          Pthread_create(&tid, NULL, thread, NULL);
      while (1) {
          clientlen = sizeof(struct sockaddr_storage);
          connfd = Accept(listenfd, (SA *)&clientaddr, &clientlen);
          sbuf_insert(&sbuf, connfd);          /* 主线程把 connfd 放入缓冲 */
      }
  }
  ```
  主线程（master）只负责 `accept` 并把 `connfd` 插入 `sbuf`；$N$ 个预先创建的工作线程从 `sbuf` 取 `connfd` 服务客户端。这就是“预线程化（prethreaded）”：省去每次连接创建线程的开销，用有界缓冲区做生产者-消费者队列。`echo_cnt` 需要统计字节数：
  ```c
  static int byte_cnt;             /* 跨调用保存的全局状态 */
  static sem_t mutex;
  static void init_echo_cnt(void) { Sem_init(&mutex, 0, 1); byte_cnt = 0; }
  void echo_cnt(int connfd) {
      int n; char buf[MAXLINE]; rio_t rio;
      static pthread_once_t once = PTHREAD_ONCE_INIT;
      Pthread_once(&once, init_echo_cnt);      /* 只初始化一次，线程安全 */
      Rio_readinitb(&rio, connfd);
      while ((n = Rio_readlineb(&rio, buf, MAXLINE)) != 0) {
          P(&mutex);
          byte_cnt += n;
          printf("thread %d received %d (%d total) bytes on fd %d\n",
                 (int)pthread_self(), n, byte_cnt, connfd);
          V(&mutex);
          Rio_writen(connfd, buf, n);
      }
  }
  ```
  `echo_cnt` 是#hl[线程安全但不可重入]：对 `byte_cnt` 和 `printf` 的保护使多线程结果正确；但它访问共享静态变量 `byte_cnt` 与 `mutex`，若在信号处理程序中重入会自死锁；按定义它不是可重入函数（可重入要求不访问任何共享数据）。
]

== 12.4 线程安全、竞争与死锁

#defn("线程安全（Thread Safety）与可重入（Reentrant）")[
  函数是#strong[线程安全]的 当且仅当 被多个并发线程重复调用时总能产生正确结果。\
  函数是#strong[可重入]的 当且仅当 被多个线程调用时#hl[不访问任何共享数据]（可重入是线程安全的子集；可重入函数不需要同步操作）。\
  四类线程不安全函数：
  #table(
    columns: (0.4fr, 1.15fr, 1.45fr, 1.3fr),
    align: (center, left, left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([类], [原因], [例子], [修复]),
    [1], [不保护共享变量], [`goodcnt` 前的 `badcnt`；`statcheck` 无共享], [P/V 信号量（有性能代价）],
    [2], [跨多次调用保持状态], [`rand/srand` 依赖静态 `next`], [把状态作为参数传入：`rand_r(int *nextp)`（唯一修复法，使其可重入）],
    [3], [返回指向静态变量的指针], [`ctime`、`gethostbyname`、`asctime`], [① 调用者传缓冲区地址；② lock-and-copy（加锁调用、复制结果到私有堆再解锁，调用者 free）],
    [4], [调用线程不安全函数], [调用 `rand`、`ctime` 的函数], [改写为只调用线程安全函数（或加锁包装）],
  )
]

#example("第 3 类修复：lock-and-copy（`ctime_ts`）")[
  #strong[题目]：下列 `ctime_ts(const time_t *timep, char *privatep)` 在 `P(&mutex)` 与 `V(&mutex)` 之间调用线程不安全的 `ctime(timep)`，并把返回字符串 `strcpy` 到调用者提供的 `privatep`，最后返回 `privatep`。说明它针对第几类线程不安全函数、为什么锁外使用返回值是安全的、调用者需要负责什么；若函数直接返回 `ctime` 的指针而不复制，会出现什么问题。

  ```c
  char *ctime_ts(const time_t *timep, char *privatep) {
      char *sharedp;
      P(&mutex);
      sharedp = ctime(timep);       /* 在锁内调用线程不安全的 ctime */
      strcpy(privatep, sharedp);    /* 复制到调用者提供的私有缓冲区 */
      V(&mutex);
      return privatep;              /* 返回调用者自己的内存，调用者负责释放 */
  }
  ```
  注意：锁只保护“调用 + 复制”，返回的指针指向调用者私有内存，调用方无需在锁内使用结果。
]

#note("常见线程不安全库函数与 `_r` 版本")[
  `asctime -> asctime_r`（类 3）、`ctime -> ctime_r`（3）、`gethostbyaddr -> gethostbyaddr_r`（3）、`gethostbyname -> gethostbyname_r`（3）、`inet_ntoa -> (无)`（3）、`localtime -> localtime_r`（3）、`rand -> rand_r`（2）。\
  标准 C 库函数（`malloc/free/printf/scanf` 等）都是线程安全的；大多数 Unix 系统调用线程安全（例外如上面的表）。`echo_cnt` 线程安全不可重入；RIO 函数线程安全且#hl[可重入]（状态全部在调用者提供的 `rio_t` 中，无静态/全局变量；每个线程用各自的 `rio_t` 即可重入，若共享同一个 `rio_t` 则连线程安全都没有）。
]

#example("竞争：传 `&i` 给线程（race.c / norace.c）")[
  #strong[题目]：下列 `race.c` 主线程在循环中执行 `Pthread_create(&tid[i], NULL, thread, &i)`，线程例程执行 `int myid = *((int *)vargp); printf("Hello from thread %d\n", myid);`。说明这里存在什么竞争条件、为什么可能打印重复编号或错误编号；写出 `norace.c` 的修复方案（如每次 `Malloc` 独立副本或按值传递），并解释为什么能消除竞争。

  ```c
  int main() {
      pthread_t tid[N]; int i;
      for (i = 0; i < N; i++)
          Pthread_create(&tid[i], NULL, thread, &i);   /* 错：N 个线程共享 i */
      for (i = 0; i < N; i++) Pthread_join(tid[i], NULL);
      exit(0);
  }
  void *thread(void *vargp) {
      int myid = *((int *)vargp);
      printf("Hello from thread %d\n", myid);
      return NULL;
  }
  ```
  若对等线程在 main 执行 `i++` 之前读 `*vargp`，得到自己的值；否则读到变化后的 `i`，多个线程打印相同编号。100 个线程的实验确实出现了重复值（多核服务器更明显）。#key[修复]：每次 `Malloc(sizeof(int))` 一个独立整数 `*ptr = i` 传给线程，线程内先读出再 `Free`（避免无意共享状态）。
]

#example("死锁：加锁顺序相反（课件死锁例 / 作业 12.28/12.29/12.30）")[
  #strong[题目]：下列程序中线程 0 循环 `P(&mutex[0]); P(&mutex[1]); cnt++; V(&mutex[0]); V(&mutex[1]);`，线程 1 把两次 P 的顺序反过来（先 `mutex[1]` 再 `mutex[0]`），初值均为 1。说明为什么可能死锁、进度图上的死锁区域如何形成，并给出统一锁顺序的修改。再回答：作业 12.28（交换两个 V 的顺序是否影响死锁）、12.29（是否死锁）、12.30（三线程 a/b/c 的锁对、违反顺序的线程、如何改写）。
  ```c
  /* 线程 0 */                    /* 线程 1 */
  for (i = 0; i < NITERS; i++) {   for (i = 0; i < NITERS; i++) {
      P(&mutex[0]);                    P(&mutex[1]);
      P(&mutex[1]);                    P(&mutex[0]);
      cnt++;                           cnt++;
      V(&mutex[0]);                    V(&mutex[1]);
      V(&mutex[1]);                    V(&mutex[0]);
  }                                }
  ```
  若线程 0 拿到 `mutex[0]`、线程 1 拿到 `mutex[1]`，两者再申请对方的锁 $->$ 永久等待（#hl[死锁]）。进度图上两块禁止区域（分别对应 $s_0$ 与 $s_1$）出现重叠的#hl[死锁区域]；进入该区域的轨迹最终卡在 `(P(s1), P(s0))` 死锁状态。#strong[#key[避免：所有线程按相同顺序获取锁]]（如都先 `P(&mutex[0])` 再 `P(&mutex[1])`，释放顺序无关紧要），这样两块禁止区域不再重叠，轨迹无路可堵。\
  #strong[作业 12.28]：交换两个 V 的顺序对死锁无影响（V 不阻塞，只改变释放时刻）；四种释放顺序都无死锁。\
  #strong[作业 12.29]：线程 1 `P(a);P(b);V(b);P(c);V(c);V(a)`；线程 2 `P(c);P(b);V(b);V(c)`——不会死锁：线程 1 申请 b 时持 a，申请 c 时已释放 b 只持 a；线程 2 申请 b 时持 c，之后不再申请新锁；等待关系无环。\
  #strong[作业 12.30]：线程 1 `a→b`、`a→c`；线程 2 `c→b`；线程 3 `b→a`。按 $a<b<c$ 排序，线程 2（c 后 b）与线程 3（b 后 a）违反顺序；偏序 $a->b->a$ 成环，无法仅靠给锁编号解决，需要改写申请顺序（如线程 3 改为先 a 后 b，线程 2 改为先 b 后 c）。实测 12.29 正常结束，12.30 卡死被 timeout 杀死。
]

#note("死锁的四个必要条件（扩展）")[
  互斥、持有并等待、不可剥夺、循环等待。打破任意一个即可防死锁：常见工程做法是#hl[固定锁顺序]（打破循环等待）、`pthread_mutex_trylock`（打破不可剥夺）、一次申请所有锁（打破持有并等待）、减少锁粒度或使用无锁结构。死锁也可能两个线程/三个线程才出现，且是#hl[非确定性]的（取决于调度）。
]

== 12.5 线程级并行（TLP）与性能

#note("硬件基础：多核、超线程、乱序执行")[
  多核处理器：单芯片上多个处理器核，共享主存与部分缓存（每核有寄存器、L1 d-cache、L1 i-cache、L2 统一缓存，共享 L3）。超线程（Hyperthreading）：单核上复制足够指令控制逻辑以处理 $K$ 个指令流（$K$ 份寄存器、PC、操作队列），共享功能单元与缓存，提高功能单元利用率。乱序处理器：指令控制把程序动态转换为操作流，映射到多个功能单元（整数/浮点运算、Load/Store）并行执行。\
  到目前为止线程用于“应对 I/O 延迟”（每客户端一线程）；多核/超线程还提供“把一个大任务拆成并行子任务提速”的机会。
]

#method("并行求和（psum-mutex / psum-array / psum-local）")[
  把 $0, dots, n-1$ 分成 $t$ 段，每个线程处理一段（$n/t$ 个元素）：
  + #strong[psum-mutex]：每加一个元素都 `P(&mutex); gsum += i; V(&mutex);`。实测 8 核机器（$n=2^31$）：1 线程 51s，2 线程 456s，4 线程 790s，8 线程 536s，16 线程 681s——多线程反而更慢！锁把所有累加串行化，每次加法都进出临界区，锁竞争 + 上下文切换把并行收益吃光。
  + #strong[psum-array]：每个线程写自己的 `psum[myid] += i`，无锁，最后主线程求和。#hl[快几个数量级]，但仍有大量内存引用。
  + #strong[psum-local]：线程先用局部变量（寄存器）`sum += i`，循环结束后 `psum[myid] = sum` 写一次。比 psum-array 更快（减少内存访问）。
]

#defn("加速比与效率")[
  $p$ 个处理器核，$T_k$ 为用 $k$ 个核的运行时间：
  $ S_p = T_1 / T_p, quad E_p = S_p / p = T_1 / (p T_p). $
  $S_p$ 若 $T_1$ 是并行版本在 1 核上的时间称为#hl[相对加速比]；若 $T_1$ 是串行版本在 1 核上的时间称为#hl[绝对加速比]（更能真实反映并行收益）。效率 $E_p$ 以百分比表示，范围 $(0, 100%]$，度量并行化开销（$p$ 个核理想 $S_p=p$、$E_p=100%$）。\
  psum-local 实测（$n=2^31$，8 核）：线程/核 1/1、2/2、4/4、8/8、16/8；时间 1.98、1.14、0.60、0.32、0.33 s；加速比 1、1.74、3.30、6.19、6.00；效率 100%、87%、82%、77%、75%。线程数超过核数后加速比不再涨、效率下降（时间片竞争）。
]

#thm("Amdahl 定律")[
  设总串行时间 $T$，其中比例 $p$ 可被加速 $k$ 倍，其余 $1-p$ 不能加速：
  $ T_k = p T / k + (1-p) T, quad T_oo = (1-p) T. $
  例：$T=10, p=0.9, k=9$：$T_9 = 0.9 times 10/9 + 0.1 times 10 = 1.0 + 1.0 = 2.0$；极限 $T_oo = 0.1 times 10 = 1.0$。含义：无论加多少核，加速上限受#hl[不可并行部分]限制（$1/(1-p)$）；串行瓶颈会让“可并行部分”的投入白白浪费。
]

#example("并行快速排序（tqsort）")[
  #strong[题目]：顺序快排选 pivot $p$ 把 $X$ 划分为 $L$（$<=p$）与 $R$（$>=p$），递归排序后返回 $L':p:R'$。说明并行快排如何设置串行阈值 `N_thresh`、如何用任务队列/线程划分 $L,R$ 两个子任务；分析阈值过大/过小的影响，并用 Amdahl 定律解释顶层 `partition` 为何成为串行瓶颈及第 $k$ 层最多加速比。
  并行版本：若元素数 $N <= N_"thresh"$（阈值），直接调用串行 `qsort_serial`；否则划分后#hl[fork 两个新任务/线程]递归排序 $L$ 和 $R$。用任务队列 `task_queue` 管理，`tqsort_helper` 对小分区串行、对大分区 `spawn_task`；`sort_thread` 取任务、`partition`、递归 `tqsort_helper`。\
  性能（$2^27$ 个随机数，8 核）：最佳加速比约 6.84X；阈值（串行分数 $F$）太小 $->$ 并行度不足/线程开销大，太大 $->$ 并行度不足或线程内存耗尽。Amdahl：顶层 partition 无法并行（1 核做），第二层最多 2X，第 $k$ 层最多 $2^(k-1)$ X——顶层划分成为串行瓶颈，小规模并行有效，大规模需要“并行划分”（Parallel Sorting by Regular Sampling，但实测因数据复制开销未获加速）。
]

#note("并行编程的经验教训（课件）")[
  + 必须有并行化策略：把问题划分为 $K$ 个独立部分（分治）；内层循环必须#hl[同步自由]（同步操作非常昂贵）；当心 Amdahl 定律，串行代码会成为瓶颈；先搭实验框架，多试不同策略与参数，再谈优化。\
  + 结合实验十二：4 vCPU 虚拟机，psum-local 在 4 线程时 $S=3.28, E=0.82$；8/16 线程受内存带宽限制，效率掉到 0.34/0.20。矩阵乘法按行划分（每线程负责若干行，只写自己的行，无需锁）；内层循环顺序（$j$ 外 $k$ 内，A 的一行与 C 的一行顺序访问，B 的一行连续）使 2048 阶单线程从 64.6s（$j$ 最内层，跨度 8KB 缓存不命中）降到 3.45s；4 线程加速比 3.3–3.75、效率 0.83–0.94；8/16 线程效率降到 0.2–0.45（超卖 vCPU + 内存带宽）。调试坑：`sum_array` 每个线程结构体 56 字节，相邻线程的 `sum` 落在同一 64 字节#hl[缓存行]上导致#hl[伪共享（false sharing）]：写出 `__attribute__((aligned(64)))` 后 4 线程从 1.94s 降到 0.32s；未预热导致缺页开销污染基准（1 线程“加速比 1.24”）。
]

=== 内存一致性模型

#defn("顺序一致性（Sequential Consistency）")[
  内存一致性模型是硬件如何处理并发访问的抽象模型。顺序一致性：所有线程的操作可以按某种全局顺序排列，使得#hl[每个线程自己的操作顺序保持不变]（程序序），而不同线程间可任意交错；即整体效果与每个单独线程的程序序一致。\
  另一个更弱的模型允许乱序/缓存导致读到旧值——需要内存屏障/原子操作。
]

#example("顺序一致性的可能输出")[
  #strong[题目]：已知初始 `int a = 1, b = 100;`，线程 1 执行 `Wa: a = 2; Rb: print(b);`，线程 2 执行 `Wb: b = 200; Ra: print(a);`，每个线程内部满足 `Wa < Rb`、`Wb < Ra`。在顺序一致性模型下，按（线程 2 打印的 a，线程 1 打印的 b）列出所有可能输出，并证明 `(1, 100)` 不可能出现；若两个核各自使用不协调的 write-back 缓存会出现什么输出，snoopy 缓存协议中的 Invalid/Shared/Exclusive 状态如何避免这种情况？

  ```c
  int a = 1, b = 100;
  /* 线程 1 */              /* 线程 2 */
  Wa: a = 2;               Wb: b = 200;
  Rb: print(b);            Ra: print(a);
  ```
  每个线程内 `Wa < Rb`、`Wb < Ra`。按 (线程 2 打印 a, 线程 1 打印 b) 记输出：\
  可能：$(2, 100)$（Wa→Rb→Wb→Ra）、$(2, 200)$（两写先发生）、$(1, 200)$（Wb→Ra→Wa→Rb）；\
  #strong[#key[不可能]：$(1, 100)$ 与 $(100, 1)$]——要同时得到 a=1 与 b=100，需要 Ra 在 Wa 之前且 Rb 在 Wb 之前，而 `Wa<Rb`、`Wb<Ra` 形成因果环（两者都要在对方之前发生）不可能。\
  若缓存不一致（每个核写自己的 write-back 缓存而不协调），线程 1 可能打印 b=100、线程 2 打印 a=1，出现违反顺序一致性的结果。\
  #strong[Snoopy 缓存]：给每个缓存块标记状态：Invalid（不可用）、Shared（可读副本）、Exclusive（可写副本）。当某缓存看到对己方 E 块的请求时，从缓存提供值并把状态改为 S；写共享块需要先使其他副本无效（写失效协议）。这样所有核看到一致的内存视图，输出满足顺序一致性（对应某个合法交错）。
]

== 12.6 典型例题与易错点

#example("例题 1：线程安全/可重入分类（作业 12.24–12.26）")[
  #strong[题目]：分别回答下列三问并说明理由：① RIO 包中的 `rio_readn/rio_readlineb` 等函数是线程安全的吗？可重入吗？为什么（状态存放在哪里，前提是什么）？② 预线程化服务器中的 `echo_cnt` 是线程安全的吗？可重入吗？为什么？③ `gethostbyname` 返回指向静态 `hostent` 的指针，如何用加锁-复制实现线程安全的 `gethostbyname_ts`？需要深拷贝哪些成员，浅拷贝会怎样？

  + RIO 函数：线程安全且#hl[可重入]（隐式可重入：状态全在调用者提供的 `rio_t` 里，无 static/global；前提是各线程用各自的 `rio_t`，共享同一个则不安全）。\
  + `echo_cnt`：线程安全（`byte_cnt` 更新与 `printf` 在 `P/V` 内，`Pthread_once` 初始化一次），但#hl[不可重入]（访问共享静态 `byte_cnt` 与 `mutex`；信号处理程序中重入会自死锁）。\
  + `gethostbyname_ts`：加锁-复制实现第 3 类线程安全：在 `P(&mutex)` 内调用 `gethostbyname`，然后把返回的 `hostent` 做#hl[深拷贝]（结构体本身、`h_name` 字符串、`h_aliases` 字符串数组、`h_addr_list` 地址数组及每项 `h_length` 字节）到堆上，解锁后返回私有副本；调用者负责释放各成员与结构体。只做浅拷贝（`*copy = *shared`）不够，指针仍指向静态区，会被下一次调用覆盖。函数仍不可重入（共享的静态区始终存在）。
]

#example("例题 2：同一套接字打开两个 stdio 流（作业 12.27）")[
  #strong[题目]：为什么基于线程的并发服务器不能在同一个已连接套接字上 `fdopen` 两个流（一个读 `fpin`、一个写 `fpout`），然后 `fclose(fpin); fclose(fpout);`？因为 `fdopen` 不复制描述符，两个流的 `fileno` 都是同一个 `sockfd`。`fclose(fpin)` 会关闭 `sockfd`；随后 `fclose(fpout)` 刷新其用户缓冲时，对已关闭的 fd 写要么 `EBADF`，要么该 fd 编号已被主线程 `accept` 分配给另一个客户端连接——数据被写进别人的连接（致命竞争，偶发极难排查）。正确做法：只用一个流或使用 RIO/`read/write`；真要两个流就用 `dup` 各自复制 fd；关闭前 `fflush` 并保证只关一次（或 `shutdown`）。
]

#example("例题 3：打印输出顺序与同步（作业 12.16）")[
  #strong[题目]：编写 `hello.c`（图 12-13）的一个版本，创建并回收 `n` 个可结合的对等线程（`n` 为命令行参数），线程打印自己的编号。给出主线程如何分配 `tid` 数组、`Pthread_create`/`Pthread_join` 如何配对、参数如何按值传递而不传 `&i`；说明 `./hello 5` 的输出行数与顺序是否确定。
]

#example("例题 4：`sbuf` 的初值与死锁判断")[
  #strong[题目]：题：$n=4$，当前 `slots=0, items=4, mutex=1`，问某生产者执行 `sbuf_insert` 会怎样。答：阻塞在 `P(&sp->slots)`（等待空槽），但不持有 `mutex`；此时消费者 `sbuf_remove` 可以先 `P(&items)` 成功，再 `P(&mutex)` 成功，取走物品后 `V(&mutex)`、`V(&slots)`，生产者被唤醒，继续 `P(&mutex)` 插入。若代码误写成先 `P(&mutex)` 再 `P(&slots)`：生产者持有 mutex 阻塞在 slots，消费者阻塞在 mutex 无法消费 $->$ 死锁。\
  问：把 `sbuf_insert` 的 `V(&mutex)` 与 `V(&items)` 交换顺序行不行？可以：V 不阻塞，先通知再解锁，最坏是消费者被唤醒后短暂等待 mutex，不会死锁；但 P 的顺序不能反。
]

#warn("第 12 章高频易错点")[
  + #key[并发 ≠ 并行]：单核分时也是并发；多核才能并行；多线程/多进程 > 核数时加速比不会超过核数，效率下降。
  + #key[线程共享进程的代码/数据/堆/fd/文件表/信号处理，只私有栈与寄存器上下文]；但操作上任何线程能读写其他线程的栈（通过指针），“局部变量天然私有”不成立（如 `msgs` 通过全局 `ptr` 被共享）。
  + `cnt++` 不是原子操作（L/U/S 三步）；临界区要包含整个读-改-写；`volatile` 只阻止编译器缓存到寄存器，#key[不提供原子性]。
  + 互斥锁初值 1；计数信号量初值 = 资源数（`slots=n, items=0`）；#key[先 P 资源信号量再 P mutex]；P/V 必须配对，异常路径也要 V；V 顺序无关，P 顺序有关。
  + 死锁看“等待环”：两个线程按#key[相反顺序]拿两把锁必可能死锁；所有线程按同一全局顺序加锁即可避免；V 的顺序不影响死锁；`trylock`/超时/一次性申请是无锁顺序时的替代。
  + 信号量不变量 $s>=0$：P 不能在 $s=0$ 时把 $s$ 变负，而是阻塞；禁止区域就是 $s<0$ 的区域，它应包住不安全区域。
  + 读者-写者第一类读者优先：第一个读者 `P(w)`、最后一个 `V(w)`；写者之间靠 `w` 互斥；可能出现写者饥饿；第二类写者优先会饿死读者。
  + 线程安全函数不一定是可重入的（`echo_cnt`）；可重入一定线程安全；第 2 类线程不安全只能靠改造成可重入（状态参数化，如 `rand_r`）解决，加锁不能使跨调用状态安全？——加锁可以保护共享状态使线程安全，但仍不是可重入；第 3 类用 lock-and-copy 或调用者传缓冲区。
  + `pthread_create` 传参不要传主线程栈变量地址（循环变量 `&i` 或 `&connfd`）；用 `Malloc` 一份或强制类型转换按值传 `(void*)(long)i`，线程内要 `Free` 堆参数。
  + 默认线程 joinable，必须 `pthread_join` 回收；分离线程 `pthread_detach` 自动回收但不能被 join；`exit` 杀整个进程，`pthread_exit` 只杀当前线程；`pthread_once` 保证初始化只一次。
  + 加速比与效率：$S_p = T_1/T_p$（绝对加速比分母是自定义串行版本时间，相对加速比分母是并行版本 1 核时间）；$E_p = S_p / p$；Amdahl 极限 $T_oo=(1-p)T$。`psum-mutex` 越并越慢（锁竞争），`psum-local` 最快（寄存器累加、最后写一次）。
  + 伪共享：不同线程写同一缓存行的不同变量会互相使缓存行失效，用对齐填充（`aligned(64)`）消除；内层循环顺序影响缓存命中，可能差 10 倍以上。
  + 顺序一致性：每个线程的操作顺序保持，线程间任意交错；`(1,100)/(100,1)` 类输出不可能；慢速写回缓存不协调会出现“读到旧值”，需要 snoopy 协议（Invalid/Shared/Exclusive）保证一致性。
]

#extend("并发与现代软件")[
  + #strong[锁之外]：原子操作（`__sync_fetch_and_add`、C11 `_Atomic`）、内存序（acquire/release/seq_cst）、无锁队列、RCU、futex、读写锁、自旋锁、条件变量与管程；死锁检测工具（TSan、helgrind）。
  + #strong[编程模型]：OpenMP（`#pragma omp parallel for`）、线程池、`std::thread/async`、Go goroutine + channel（CSP）、Erlang actor、Python GIL 下的多进程、JavaScript 单线程事件循环（Node.js）正是本章事件驱动模型的现代版。
  + #strong[性能工程]：多核扩展性受内存带宽、缓存一致性、伪共享、NUMA、超线程共享单元限制；Amdahl 定律提醒先找串行瓶颈；性能测量要预热、多次取最快、控制变量（实验十二的经验）。
  + #strong[安全与可靠性]：数据竞争导致的安全漏洞（TOCTOU、双花）、死锁导致服务不可用、信号处理与线程混合的异步安全问题；线程安全库设计原则（无状态、可重入、不可变数据）。
]



== 易混对比与条件失效（速查卡）

#table(
  columns: (1.05fr, 1.75fr, 1.7fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([易混点], [正确区分], [条件失效会怎样]),
  [并发 vs 并行], [并发=时间重叠（单核分时也算）；并行=多核同时执行], [把单核多线程当真正提速；超核数效率下降],
  [线程 vs 进程], [线程共享代码/数据/堆/fd，私有栈/寄存器；进程私有地址空间], [以为线程局部变量天然安全（可被指针共享）；进程间误用全局变量],
  [互斥 vs 计数信号量], [互斥锁初值 1 保护临界区；计数信号量初值=资源数], [`slots/items` 初值写反；先 P mutex 再 P slots 死锁],
  [竞争 vs 死锁], [竞争=结果依赖交错；死锁=循环等待永不推进], [用随机 sleep 掩盖竞争；以为无环也可能死锁],
  [线程安全 vs 可重入], [线程安全可加锁；可重入要求不访问共享数据、无需同步], [lock-and-copy 浅拷贝仍指向静态区；echo_cnt 在 handler 重入自死锁],
  [snoopy vs 非一致缓存], [snoopy 维护 I/S/E 一致视图；无协调 write-back 可读旧值], [认为顺序一致下 (1,100) 可能出现],
)

#chsend(
  [三种并发服务器：进程（私有地址空间、父关 connfd/子关 listenfd、收僵尸）、事件（select/epoll 单线程、不能多核）、线程（共享地址空间、栈私有、pthread create/join/detach/once）；共享变量判定与 `badcnt` L/U/S 非原子；进度图：临界区重叠=不安全区，安全=不进入；信号量 P/V 原子、$s>=0$、禁止区包住不安全区；`sbuf`：mutex=1/slots=n/items=0，先 P 资源再 P mutex；读者-写者 readcnt 首进末出；预线程化 sbuf+pthread_once+echo_cnt；线程安全四类、可重入无共享；死锁=等待环，统一锁顺序；$S_p=T_1/T_p, E_p=S_p/p$，Amdahl $T_k=p T/k+(1-p)T$；psum-mutex 最慢、local 最快；伪共享 64B 对齐；顺序一致 (1,100) 不可能，snoopy I/S/E。],
  [并发服务器 12.1｜竞争/信号量 12.2｜经典问题与线程安全 12.3｜性能/一致性 12.4｜完整题见《作业精讲》第 12 章],
  [① `fork` 并发 echo 服务器父子各关什么 fd？② 为什么 `sbuf` 必须先 P slots/items 再 P mutex？③ 线程不安全四类各举一例与修复？④ 12.29 为什么不死锁？⑤ 串行 30%、8 核 Amdahl 加速比与极限？],
  [① 子关 listenfd、父关 connfd（否则端口占用/连接不释放/fd 泄漏）② 先拿 mutex 再等资源会与消费者互等成环死锁 ③ 共享变量未保护(`badcnt`→P/V)；跨调用状态(`rand`→`rand_r`)；返回静态指针(`ctime`→caller buffer/lock-copy/`ctime_r`)；调用不安全函数(改调安全函数) ④ 等待关系无环：T1 等 b 持 a、等 c 只持 a；T2 持 c 等 b 后不再申请 ⑤ $T_8=0.7T/8+0.3T=0.3875T$ $->$ $S approx 2.58$；极限 $1/0.3 approx 3.33$],
)
