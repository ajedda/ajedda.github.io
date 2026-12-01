---
layout: post
title: "Achieving order in distributed systems - Part 1"
categories: algorithms
keywords: distributed algorithms; total order;
published: true
style: |
  .post-content p {
    text-align: justify;
  }
---

Consider this problem in a distributed system. You have two nodes $u_1$ and $u_2$. Each of them sends a message to two other nodes $v_1$ and $v_2$. Node $u_1$ sends message $m_1$, whereas $u_2$ sends $m_2$.  We assume the time for a message to traverse a link is unpredictable. We can have a situation where the receiver node $v_1$ receives $m_2$ then $m_1$, and $v_2$ receives $m_1$ then $m_2$. In other words, both $v_1$ and $v_2$ received the messages in different orders. This happens even if the links used in the network are FIFO (that is, if a $u$ sent two message $m_1$ to $m_2$ to $v$, then $v$ receives it in the same order they were sent). 


<figure markdown="1">
  <img src="/assets/images/order_in_ds/message_reordering.png" alt="u1 and u2 messages arriving at v1 and v2 in different orders">
  <figcaption>Two clients send concurrently; each receiver observes a different order.</figcaption>
</figure>


This behaviour causes problems in situations where receiving nodes are expected to behave similiarly. For example:

- **State machine replication**: the nodes $v_1$ and $v_2$ are running the same state machine starting at an initial state. Each message is an event that move the machine to a new state. If the order of the messages is not the same, the end state may not be the same. 
    
- **Event sourcing**: both nodes are running *different* state machines. However, if the order of the messages is not the same, the state of the system as a whole is inconsistent and wrong. As an example, in a trading system, the messages are order create and update events. Node $v_1$ may be a trading engine, whereas $v_2$ may be an analytics system. Or a more popular example, in an event sourcing system, $v_1$ may update the inventory database while $v_2$ notifies the users. 

Our objective therefore to guarantee that all nodes receive the messages in the same order, we call this a *total order*. Any order is accepted as long as it is the same for all nodes. This problem is called *total order broadcasting*. 

<figure markdown="1">
  <img src="/assets/images/order_in_ds/tob_symmetric_nodes.png">
  <figcaption>In this example, a node sends a message to itself. This allows it to play two different roles at the same time (client: initiating the broadcast), and replica (receiving and storing the messages). The network is *symmetric* here. This version of total order broadcast is more common in distributed algorithms courses. 
</figcaption>
</figure>

The problem is not trivial. Its solutions are covered under various topics in distributed systems theory. Sometimes, its solutions are spread multiple sections or paragraphs in system design papers, or hidden under some smart engineering decisions or optimization techniques. My aim here is to survey *ideas* to solve this problem and then show how practical (and sometimes theoritical) systems use these ideas (or combination of these ideas) to solve it.  

The most popular approach to solve this this problem is to use a special node that acts as a *sequencer*. It comes in different forms. I will argue that pretty much all solutions to this problem are variants of this approach. This is a survey of ideas (instead of algorithms and systems). I will try my best to show how pratical systems combine such ideas in their design and solutions. 

The first parts of this article assume the network is failure-free, which is as I will show is not uncommon. I will then progressivly add failures to the assumptions and show what kind of problems such failures introduce. This progressive introduction of failure will lead us to some more complex algorithms such as Paxos, Raft, and others. My aim is to logically derive every algorithm used in this paper. I hope I follow a different approach that help the reader the why's instead of the how's of the complex algorithms and systems that solve the total order broadcasting problem. Of course, I want to show how important and practical this problem (and that you actually can find it in surprising environemnts). 




## Definitions
Let's start with some terminologies. The nodes where the messages are created are called the *clients* (e.g., $u_1$ and $u_2$). The nodes that receives the messages are called the *replicas*. I may sometimes refer to the replicas as *nodes*, specifically when the clients can be understood as external entities. Note that nodes can have multiple roles as will be clear later in this post. 



We assume that the network is *asynchronous*.  This means that the time it takes for a message to arrive from a sender to a receiver is unpredictable and unbounded. It may takes 1ms, 1 minute, or 100 years. We assume that a message may not arrive at all (i.e., the link failed to deliver the message). Unless otherwise mentioned, we assume that the links are FIFO. In practice, we assume the message delays are bounded. We consider a link failed to deliver a message if the delay is above a certain (perhaps variable) threshold. 

The sequence of messages received at any single replica is called a *log*. Our objective is to ensure that all replicas have eventually the equivalent logs. Message delays can cause the messages to arrive late, hence the replica logs may be different, but eventually equivalent. Message delivery failures cause the replica logs to be different. 



## The pass-through sequencer
In the pass-through sequencer approach, there should be a node that serves as a sequencer. The clients sends their messages to the sequencer. The sequencer broadcasts its messages to all replicas. The sequencer can decide the order it wishes for sending the messages. Generally, the sequencer sends the messages according to the order it receives them. This will guarantee that all replicas receive the messages in the same order decided by the sequencer provided that the sequencer outgoing links are FIFO (e.g., TCP). 

 
<figure markdown="1">
  <img src="/assets/images/order_in_ds/pass_thru_sequencer.png" alt="The message of u1 and u2 are ordered by a sequencer">
  <figcaption>The message of u1 and u2 are ordered by a sequencer.</figcaption>
</figure>

This solution suffers from two main issues. The throughput of the system is restricted by the sequencer, and the sequencer is considered a single point of failure. Despite this, this approach is the most popular in practice.  For now, I am only interested in problems caused bt message delays. Failures (which is an extremly important topic) will be discuss in another post. 

## The underlying topology is the sequencer
This sequencer gets its power from restricting (or more specifically delegating) the  writes to be originated from a single node (i.e., single writer). Some systems assume there is only one writer client (which is essentially a sequencer) [btrlog]. Other systems organize the underlying network topology such that there is only one writer. A **star** network is an example of such systems. These topologies are found usually of under the name **master-backup architectures**. In this architecute, one of the replicas serves as a master. The others serve as backups. The clients communicates only with the master. This topology is well used in the literature. 

<div class="opinion" markdown="1">
**Is this a pass-through sequencer?**

Yes it is, at least in the context of this problem. The master replica play two roles; sequencer and replica. From a software engineering prespective, the sequencer can be shown as a different node. The message delay within two components running on the same node is negligible, but this does not change the main idea.
</div>

Another topology is the **rooted tree**. The clients communicate with the root. The root forwards the message down the network until it reaches the leaves. This reduces the writer bottleneck on the root and delegate some of the work to the non-leaf nodes. 

We can also organize the nodes in a **chain** (or a linked list). The clients send their messaegs to the head. The head node forwards it to next neighbor. The message keep being forwarded until it reaches the tail. Similarly, the nodes can form a **ring**. This is a popular topology and can be found in hardware as a network of processors, or for servers in the internet. To gurantee the required total order, the messages should be directed in one direction (e.g., clockwise). Following such direction,  the clients can reach out to any node in the ring while still the total order is guaranteed. 

These topologies can be found in different forms in practical systems . For example, a distributed database can divide its data into multiple partitions, each partition is responsible for a subset of the data (organize by key for example). Each partition of data may served by one master and a set of follower replicas as backup. 

We also find chains and rings in *distributed hash tables*. Take Chord [] for example. The nodes are organized in a ring. Each node is responsible for the objects whose ids are hashed in a given numeric interval. A client writing an object with unique key *a* would reach out to any node in the ring. That node will forward it to its neighbors until it reach the node responsible for *a*. The read path is similar. To decrease the length of this path, the nodes forward their messages via long edges (e.g., to the 2nd, 4th, 8th, etc. .. neighbors).  No total order is required so far. However, nodes backup their data on their neighbors and that forms a chain (or two chains if two directions are followed) and this is where total order is required. 

<div class="aside" markdown="1">
**What about reads? Consistency and Shared logs**

Each replica node can be modeled as at least two logical components or layer: 1) the total-order broadcast (TOB) layer, and 2) the application layer. The TOB layer receive messages from other nodes. It process the messages and, after certain conditions or events, it *deliver* the message to the application layer. The term *deliver* is often used in the theoritical distributed system domain. The term *commit* is equivalently used in the domains of systems and databases. The application layer appends the new message to its *log*. 

When the application layer of node $v_1$ reads its log (or the tail of its log), is it guaranteed to have the same message read by another node $v_2$? That depends on the underlying system. Because the tail of $v_1$ can be $m_{42}$ but $m_{42}$ is not delivered to $v_2$ yet.  We have to do extra work to guarantee that $v_1$ and $v_2$ has the same reading at any specific time. This extra work is not always necessary though and can be harmful in certain systems. This is a problem of *consistency*. 

Solutions for the consistency problem often combine the TOB layers under one system (or, a black box). The clients submits write and read requests to the system. These requests are routed within the nodes of the system according to certain requirements using a mechanism specific to the system implementation.  

Let's consider the star topology as an example, or *master-backup* architecture. The writer submits a write request for message $m_{42}$. That request is routed to the master. The master has two options: 

  1. *Synchronous replication*: the master commits $m_{42}$, send ack to the client, and then forwards $m_{42}$ to its followers. 
  2. *Asynchrnous replication*: the master commits $m_{42}$, forwards $m_{42}$ to its followers, waits for the followers ack, and then send an ack to the client. 

The reader client submits a read request to read the log tail. The system (through some function) may : 
  
  1. *Case 1: route this request to the master node:* and hence gets back the last written message in both replication modes. 
  2. *Case 2: route this request to any follower node:* and hence get the last written message in the synchronous replication mode, but may end up with out-of-date messages in the asynchronous replication mode. 


<figure markdown="1">
  <img src="/assets/images/order_in_ds/master_backup_sync_replication.png" alt="Synchronous replication in the master-backup architecture">
  <figcaption>Synchronous replication in the master-backup architecture.</figcaption>
</figure>

<figure markdown="1">
  <img src="/assets/images/order_in_ds/master_backup_async_replication.png" alt="Asynchronous replication in the master-backup architecture">
  <figcaption>Asynchronous replication in the master-backup architecture.</figcaption>
</figure>

We  call the system that follows case 1 as *strongly consistent*, and we call the system in case 2 as *weakly consistent*. Note that there is a penality for guranteeing strong consistency. 

Weak consistency comes in different forms. One form is *eventual consistency* which indicates that eventually, when there are no more writes, all clients will end up reading the most up-to-date version of the data structure (or, the most up-to-date tail of the log). Consistency is a large area of research that I won't focus too much on it later. I refer the reader to [] for a nice light reading, and [] for a much deeper survey. 

What should we call such blackbox system? It is a distributed data store for sure. In our case, I will refer to this system as a *shared log*, because: 
  
  1. We are interested in achieving total order of message delivery for all replica nodes
  2. We write to the tail of each replica's log
  3. We read from the tail of each replica's log. 

Shared logs are widely used components in microservices, distributed databases, and cloud applications. We will refer to different implementations of shared logs later in this blog post. 
</div>

<div class="aside" markdown="1">
**The read path in chain topology**

The chain topology handles strong and weak consistency differently. In a chain topology, a client sends its message to the head. The head forward it down until it reaches the tail. The tail sends back an acknoweldgment. That acknoweldgment can go through the tail previous node until it reach the head, and then to the client. To reduce the acknoweldgment path, we can allow the tail to send the acknoweldgment back directly to the head or to the client. The message is considered committed at this point. We have a few challenges now: 

1. *What happens if a reader wants to get the last committed message?* That should be guaranteed if any read request is routed to the tail node (that is the solution introduced in []). But the tail node will experience heavy load if all read requests are routed to it. 

2. *What happens if read requests are routed to any node in the chain?* We will end up with a situation where two concurrent read requests may not return the same result. Here is an example: 

Assume the chain consist of $v_h$ (head), $v_1$, $v_2$, and $v_t$ (tail). Assume that at this point of time the write request reached $v_h$ and $v_1$, but not $v_2$, $v_t$. We will read the last committed message if the read request reached $v_1$, but a less up-to-date message from $v_2$. That can be accepted in some systems, and we call it *eventual consistency* (because eventually $v_2$ will have the most up-to-date message). 

If we always want to get the last committed message (i.e., *strong consistency*), any node getting a read request should compare its log against the tail (because it always has the last committed message). *How can we implement this?* any write request must be acknoweldged by the tail and that acknoweldgment must reach all nodes in the chain. This ack message can go from the tail node, to its previous node, until it reaches the head and client. If a node receives a read request while it is waiting for acknoweldgment from the tail, it can either wait or forward the request to the tail. This is the solution of []. Note that achieving strong consistency as in [] prevents us from having the tail sending back its ack message directly to the client. 
</div>


<div class="todo-marker">Chain replication images</div>

<div class="opinion" markdown="1">
By now we can see that the underlying topologies such as star, chain, ring, or rooted tree are not used to achieve total-order broadcasting only. These topologies achieve other objectives as well. In other words, **total-order is a side effect. This side effect is not always discussed with enough attention, and that can be dangerous.** It is like those few lines of code that a new team member decides to remove to improve the performance and end up with a prod outage instead. Take these examples:

- All nodes in a star topology may broadcast concurently, and their messages are guaranteed to be delivered at each other replica in the same order. That's because all messages have to pass by the master, and the master acts as a sequencer. We can achieve the same objective in a rooted tree. That is, all nodes can broadcast their messages and the messages will be delivered in the same order provided that the messages pass by the root. If someone decided to make this broadcast path shorter (e.g., let a non-leaf node pass down a message that it received from a its child instead of its parent), then the total order is not guaranteed anymore.  

- In Chord or generally a ring topology, the total order is not guaranteed if a node decided to send two messages for replication but followed  different paths in each time. 

These can be hypothetical problems. But in reality, some systems employ crazy optimizations sometimes.  I am not saying that these problems discussed in these examples are hard or require a lot of attention from this blog post. I will have to discuss, however, an optimization that creates a challenging problem in the next section. It will introduce many interesting solutions. 
</div>


<div class="todo-marker">The words deliver and commit should be defined</div>

<div class="todo-marker"> Is practical systems a good description? </div>

## Seperating the data from the sequence identifier
The sequencer can experience heavy load especially when the messages are large. To solve this, the data and the control messages are sent in different channels. There are two sequencer variants that follow this approach. In both variants, we assume that each message consist of data and a unique identifier. 

In the first variant, the client broadcasts its message $\(m, \mathsf{id}(m)\)$ to all replicas, where $\mathsf{id}(m)$ is the message unique identifier. The client also sends $\mathsf{id}(m)$ to the sequencer, which assigns a sequence id $\mathsf{seq}(m)$ and broadcast it to the replicas. If all steps are succesful, the replicas receive $m$, $\mathsf{id}(m)$, and $\mathsf{seq}(m)$.  I will call this sequencer variant the *ID sequencer*. 

<figure markdown="1">
  <img src="/assets/images/order_in_ds/id_sequencer.png" alt="ID sequencer">
  <figcaption>The ID sequencer: the client sends the payload (m1 in this case) to the clients. Once acknowledged, it sends the id of the message to the sequencer. The sequencer order the received message identifiers, and forward to all replicas. </figcaption>
</figure>

In the second variant, which I will call the *ticketmaster sequencer*, the client asks the sequencer for a unique monitinacally increasing sequence numer for a message $m_1$, denoted $\mathsf{seq}(m_1)$. The client then broadcast $m_1$ and $\mathsf{seq}(m_1)$ to all replicas.  In both variants, a replica will commit (or, in distributed algorithms terms, *deliver*) the messages it receives based on the sequence ids. 

<figure markdown="1">
  <img src="/assets/images/order_in_ds/ticketmaster_sequencer.png" alt="Ticketmaster sequencer">
  <figcaption>The Ticketmaster sequencer: the client request a sequence id for message m (denoted, seq(m)) from a sequencer.  Then, it broadcasts the (m, seq(m)) to all replicas.  </figcaption>
</figure>

The unpredicatble message delays can complicate the implementation of this commit procedure. It becomes even more challenging when we start consider message transmission failures. Consider the following example in the ticketmaster sequencer. The first client broadcasted $(m_1, \mathsf{seq}(m_1))$. The second client broadcasted $(m_2, \mathsf{seq}(m_2))$. A replica $r$ received $(m_2, \mathsf{seq}(m_2))$ but not $(m_1, \mathsf{seq}(m_1))$. This situation is called a *hole* in the log. What should replica $r$ do in this case? 1) it can wait until $(m_1, \mathsf{seq}(m_1))$ is received. But for how long? this can be blocking the application unncessarily. 2) it can wait $(m_1, \mathsf{seq}(m_1))$ is received *or* a certain time thershold or deadline passes. But what happen if it receives $(m_1, \f(m_1))$ after that threshold passes? Should you ignore the $m_1$ totally at that level? what if some other replica received both $m_1$ and $m_2$? then the two replicas logs won't be consistent. How would you know that such consistency happened? and if you were able to detect this situation, how would you handle this inconsistency? or perhaps, how would you prevent such inconsistency from happening? The solutions to these problems often depend on the system we are dealing with and its priorities. Such solutions can be special-purpose sometimes and I won't spend too much on them. 

<div class="aside" markdown="1">
**The ID sequencer in Google File System** 

Google has a distributed file system called GFS, or **Google File System** []. A file consists from a sequence of fixed size chunks.  A chunk is replicated in a number of storage servers (or chunk servers). There is a centralized meta server that manages the mapping between chunks and files, and the mapping between the chunks and chunk servers. The write path goes as follow. The writer requests from the meta server to write in a file starting from a certain offset. The meta server calculate from the offset which chunk will be written. The meta server returns the chunk servers responsible for that chunk, and it assigns one of the chunk servers as a leader. The client broadcasts the data to all chunk servers. Upon the receipt of acknoweldgment for all of them, the client sends a request to the leader. The leader will assign a sequence number and sends it all its followers (i.e., other chunk servers). The leader sends acknoweldgment to the client. All chunk servers commit once they receive the sequence number (note: the leader sends it to itself). The master works as an ID sequencer. 

 There are two points I want to discuss here: 

  - The client does not send the data message to each chunk server. It sends the data message to the closest chunk server. That server will forward it to the *closest* chunk server. This goes on until all of the chunk servers receive the message. That's a chain. It is created from this closness function that Google designed. 


  - The leader chunk server commits its data message as soon as it creates the sequence number. It sends back an acknoweldgment to the client, and sends the sequence number to its followers. What happen if the sequence number never reach a followe because of a failure? Inconsistent replicas.  This is a design decision by GFS. It is not a problem. The leader can wait for the follower acknoweldgments before acknoweldging the client. This mechanism is called *synchronous master-backup replication* compared to the *asynchronous replication* employed by GFS. This is an important topic that I will have to talk more about it later when introducing failures, and specifically broadcasting with the existence of failures. 


<figure markdown="1">
  <img src="/assets/images/order_in_ds/gfs.png" alt="Google File Storage">
  <figcaption>An illustration of a simple write-path for Google File Storage (GFS). (1) (2) show the communication between the client and meta server to get the set of replicas and their leader. At (3), the client broadcasts the message data by sending it to the closest server, which will forward it to the others. Then (5), the client requests from the leader to broadcasts the sequence ids. </figcaption>
</figure>
</div>

<div class="aside" markdown="1">
**The ticketmaster sequencer in Carfu**

Carfu [] is one of the first large-scale implementations of a shared log. The system has high impact on distributed databases and cloud applications. The idea goes as follow. We want to use hundreds or thousands of flash disks (or flashes) to implement a shared log. We want to take advantage of the cost, performance, and properties of these flash disks. We partition the log under many flashes. Each responsible for a range of slots. A slot can either be empty or has an entry (a message in our terms). A slot can be written once only. The system overall allows the writer to append to the tail, and the readers to read $k$ slots from the tail.  Each range of slots is replicated. For example, flash $F_1$, $F_{101}$, $F_{201}$ may be responsible for the slots $[1000-1500)$, and $F_2$, $F_{102}$, $F_{202}$ are responsible for $[1500-2000)$. Each client has a map (or, projection) that maps the slot index to the flashes that store it. 

The client knows that a certain range belong to a certain flash. Therefore, it knows the flash that contains the log tail. The client, however, does not know the exact index of the tail slot. To solve this problem, Carfu has a sequencer (implemented as a light weight process in the network) that keep assign the sequence id to the writer before writing (i.e., a ticketmaster sequencer). There are two important features in Carfu that I want to discuss: 

1. There will be holes in the log in case of failure or delays since we are using a ticketmaster sequencer. Carfu has a a process that go through the holes and write a junk value on it if that hole isnt written for a specific duration of time. But what if that process wrote a junk in one replica, but not the other? 

2. Carfu states that the system will work without a sequencer. In such case, the client runs a global function to get a hint of where the tail may be. It attempts to write on that slot if it is empty. But what if two clients $v_1$ and $v_2$ got the same tail index $i$. $v_1$ wrote in slot $i$ in the replica flash $F_{42}$, while $v_2$ wrote in slot $i$ in flash $F_{142}$? 

In both problems above, we must use a total-order broadcast for replication. Carfu solution is to organize the replicas as a chain. The writes go to the chain head as in chain replication. 
</div>

## Can time be a ticketmaster sequencer? 

Assume the clients have access to a wall clock that is common to all. Instead of requesting a sequence id from the sequencer, the clients can use the wall clock time as the sequence id. A client $v$ broadcasts $m$ and $\mathsf{seq}(m) = (\f{clock}(m), \id(v))$, where $\f{clock}(m)$ is the time of creating $m$. We append the node $\id(v)$ to $\mathsf{seq}(m)$ to break the symmetry when two nodes creates two messages at the exact same time. The sequence id is monotincally increasing and can guarantee a total order of messages at all replicas. Unfortunatley, this makes the *holes* problem more annoying. Here is why. Assume we are using the ticketmaster sequencer as given above. When a replica $u$ recieves a message $m$ with sequence id 42, $u$ knows for sure that there must be another $m'$ with sequence id 41. But this is not the case when using the wall clock as sequencer. If a replica $u$ received message $m$ with timestamp 10032, $u$ cannot know whether there is another message $m'$ on the way with timestamp 10031 or less. Therfore, should $u$ deliver $m$? We need to use additional mechanisms to solve this challenge. 

### Epoch-based Total-Order Broadcasting
The first algorithm I want to discuss is based on organizing the exchange of messages in *epochs*, also called *cycles* sometimes. It goes as follow:  
  1. A client buffer all its messages within an epoch, and brodcast them to all replicas at the end of the epoch. The client broadcast empty message if it has nothing to send. 
  2. A replica buffers the messages; deliver the messages of a given epoch $i$ only if all epochs smaller or equal to $i$ are complete (i.e., the replica received this epoch messages from all clients). 

```python
"""
Algorithm: Epoch-based Total-Order Broadcasting at client 
"""
epoch = 0
M = []

upon broadcast(m):  # at client v
  M.append(m)

upon epoch is done event: # at client v 
  
  send BROADCAST(epoch, M) to all replicas
  epoch = epoch + 1 
  epoch_messages = []
```
{: data-words="upon"}

```python
"""
Algorithm: Epoch-based Total-Order Broadcasting at replica 
"""
epoch_messages = dict()

upon receive BROADCAST(epoch, M) from v:  # at replica 
  epoch_messages[epoch].insert(v, M)
  while True: 
      e = min(epoch_messages)  # epoch messages list with minimum epoch
      if not is_complete(e): 
          break  
      deliver epoch e messages 
      delete epoch e from epoch_messages  
```
{: data-words="upon"}


The challenge here is how to define an epoch. An easy method is to use a *controller* node (i.e., a node that announces the end of an epoch to all nodes).  The controller can use its own clock (e.g., an epoch lasts 10ms). This architecture exists in controlled environments; it is not that interesting for us here. 

Another method is compute the epoch number from the nodes local clocks. There is no special nodes here. Each node can use a simple function such as the one below: 

```python
def get_epoch(ts): 
  return ts // 100    // floor division.  
```

Using such simple method, we can limit the epoch time to 10ms, 1sec, etc .. . However, we can easily observe performance degradation if the clocks are out of sync. For example, assume that at this exact moment you are reading this text we have two clients $v_1$ with local clock 10032 and another $v_2$ with local clock 9242. Client $v_1$ is in epoch 100, while $v_2$ is in epoch 92. This means that for a replica to process epoch 100, it has to wait until $v_2$ reaches 100. All of $v_1$ messages are delayed just because $v_2$ clock is lagging. Unfortunatley, we will keep finding this problem anytime the clocks are not synchronized. We can use specialized hardware to keep the clocks synced. Or, we can use logical clocks (and keep syncrhonizing the clocks through a lot of message exchange as we will show next). 



### Logical clock for ordering 

The algorithms of this section use the idea of **Lamport logical clocks**. These clocks work as follow. Each node $v$ has a local counter that represent its logical clock, denoted `logical_clock(v)`. Each message sent should be stamped with the value of the sender logical clock. Upon reception of a message, the receiver update its logical clock using the following formual; `logical_clock(u) = max(logical_clock(u), msg.ts) + 1`. Every time a node sends a message, it increases its `logical_clock`. Two properties are satisfied using this mechanism: 
  1. A local event $e_a$ at node $v$ (such as send or receive) that happened before another event $e_b$ indicates that the timestamp of $e_a$ is less than $e_b$. 
  2. If $e_a$ is a send event for message $m$, and $e_b$ is a corresponding receive event, then timestamp of $e_a$ is less than $e_b$. 
 

I will discuss two algorithms in this section. The first is due to Attiya and Welsh. I will call it **AW's algorithm**. This algorithm assumes FIFO channels. It also assumes that all nodes know each other. In our case, it will be executed by the replicas which will be communicating with each others. A client aiming to broadcast a message will contact any replica. The employs three ideas: 
  1. The sequence id is taken from the local logical clock, just before broadcasting the the message. 
  2. The replica delivers a message only if it sure that the logical clock of all other replicas is larger (and hence every future message will have higher sequence id). This requires that all replicas keep track of all other replicas last known clocks.  
  3. The replicas continously update their local clocks by exchanging messages. 

The trick is in updating the clocks. This is done using the TS_UPDATE message in the psuedocode below. 

```python 
"""
AW's broadcasting algorithm
"""
upon broadcast(m):  # at  client v
  send BREQ(m) to any replica 

upon receive BREQ(m) from client v:   # at replica u 
  ts = ts + 1     # ts is the logical clock of the local node. 
  insert to pending {msg: m, ts: ts}   # pending is a queue ordered by (ts, id)
  send PREPARE(m, ts) to all other replicas

upon receive PREPARE(m, ts_i) from replica u_i: # at replica u 
  replicas_timetamps[u_i] = ts_i
  insert to pending {msg: m, ts: ts_i, id:u_i}

  if ts_i >  ts:            
      ts = ts_i                                 # Update local timestamp if needed
      send TS_UPDATE(ts) to all other replicas  # announce this update to all other replicas.
  
  deliver_pending() 

upon receive TS_UPDATE(ts_i) from replica u_i: 
  replicas_timetamps[u_i] = ts_i      # always increasing
  deliver_pending() 

def deliver_pending(): 
  while not pending.empty():
      (m, ts_i, id_i) = pending.min()    
      # deliver the smallest message in pending only if its timestamp is less than or equal to 
      # to all other replicas timestamps. 
      if all([(ts_i <= t ) for t in replicas_timetamps]):    
        deliver m 
        pending.pop() 
```
{: data-words="upon"}

I will explain this algorithm using an example. Each replica assume that every other replica start at zero (because it does not know that the initial clock of those replicas). Assume $u_1$ clock (i.e., `ts`) is 100, while $u_2$ clock is 42. Replica $u_1$ initiates a broadcast, it has to update its clock (it becomes 101). Replica $u_1$ cannot deliver its own message yet. Node $u_2$ clock according to $u_1$ is 0 and hence less than 101. Replica $u_2$ may have initiated a broadcast at the same time. Therefore, we have two cases:

- **Case 1**: if $u_2$ initiated the broadcast at the same time, then its message will have `ts_i = 43`. $u_1$ will receive this message, insert to the `pending` queue. Replica $u_1$ definitly cannot deliver its own message. The delivery of $u_2$ message will depend on other replicas clocks. 

- **Case 2**: whether $u_2$ did or did not initiate a broadcast, it will eventually receive $u_1$ message with timestamp 101. $u_2$ will update its own clock (because $u_1$ ts is 101 at this point and hence larger than $u_2$ clock which is 42). Now $u_2$ update its clock and announce it to all other replicas using TS_UPDATE. Replica $u_1$ knows now that $u_2$ is not blocking it from delivering its own message. 

AW's algorithm is not cheap at all. Broadcasting a single message takes $O(n)$ for the actual message, and $O(n^2)$ for TS_UPDATE messages. We can reduce the number of the TS_UPDATE messages using timers (e.g., broadcast TS_UPDATE at most once a second, etc...). This is similiar to the epoch-based broadcasting algorithm discussed above. 

Welch and Attiya algorithm exchange more messages because the replicas keep broadcasting TS_UPDATE messages. That's $O(n^2)$ that can be optimized by broadcasting such announcing at the end of a time interval (similiar to epoch-based broadcasting). 


**Skeen's algorithm** is another total order broadcasting algorithm. It use similiar ideas, but differ in two important points; 1) the client picks the sequence id, and 2) the replicas do not communicate with each others. It assumes that a replica know all the clients. 

It runs in two phases. In the first phase, the client updates its clock by contacting each replica in sequence. The client new clock should be greater than all replicas clocks by this time. In the second phase, the client sends the message with its new clock. 

The replica will only deliver if it sure that it will not receive any message with higher sequence id.  To achieve this in an efficient way, the replica keeps track of any message sent during phase 1. 


```python
"""
Skeen's algorithm at client v
"""
upon broadcast(m):                     
  data_m = m.data() 
  id_m = m.id() 
  ack_prepares[id_m] = []
  send PHASE_1(id_m) to all replicas   

upon receive ACK_PHASE_1(ts_m, id_m):   # at client v
  ack_prepares[id_m].append(ts_m) 
  if received ACK_PHASE_1 from all replicas: 
      seq_m = max(ack_prepares[id_m])
      send PHASE_2(id_m, data_m, seq_m) to all replicas  # start Phase 2
      
```
{: data-words="upon"}
```python
"""
Skeen's algorithm at replica u
"""
ts = 0    # initial clock 

upon receive PHASE_1(v, id_m):         # at replica u
  insert entry {ts: ts, id: id_m, data: None} to queue pending ordered by (ts, id) 
  send ACK_PHASE_1(ts, id_m) to v 

upon receive PHASE_2(id_m, data_m, seq_m): # at replica u
  ts = max(ts, seq_m) + 1   # this is important
  
  # update buffered entry message data and sequence id, 
  # Note that the new sequence or sequence id can only be larger or equal.
  pending.erase(id=id_m)  
  pending.insert({ts: seq_m, id: id_m, data: data_m})
  
  while not pending.empty(): 
    e = pending.min(): 
    if e.data == None:     
        break           
    deliver e.data 
    pending.pop() 

```
{: data-words="upon"}


Skeen's algorithm requires two phases each with $O(n)$ messages exchanged.  What makes it efficient like that (compared to AW's algorithm) is how the replicas buffer phase 1 messages. This idea prevents a node (whether client or replica) from exchanging messages to announce clock updates, and also prevents the node from keeping track of other nodes clocks. 



**Time sequencers in real applications**

Despite the problems of time as sequencer (whether physical or logical), we see these algorithms used in important distributed systems.  Skeen's total order broadcasting algorithm, for example, was used in the ISIS project, which was a widely adopted distributed systems framework in 1980-1990's. Fun fact: Skeen did not publish his algorithm. It was a private communicate between him and the creators of ISIS.  

Below I will discuss three related systems. Tempo, Calvin, and Aurora DSQL. I will only focus on the parts of these systems that are related to this curret topic, and I will try to simplify them as much as possible. 




<div class="aside" markdown="1">
**Tempo: a combination of Skeen's and AW's algorithms?**

Tempo is an interesting state machine replication algorithm. It is designed for failure-prone networks. 

Fault-tolerant algorithms, as I will show later, are designed to tolerate a specific number of failures (usually, denoted $f$), and specfic types of failures (that is, not all failures are of the same type. A lying node is much more difficult to deal with than a node that fails from time to time, and that's much more harder to deal than a node that stops after crashing). Anyways, Tempo when there are no failures at all is quite interesting. It is similiar to Skeen's and AW's algorithm. It goes as follows (after minor modifications for the case of failure probability is zero). Note that I do not want to assume f=0 because the paper uses f>=1 in its correctenss proofs and I want to keep those unchanged. 

There are $n$ replicas. A client that wants to broadcast its message $m$ reaches out to any replica, call it $v_1$ now. Then, $v_1$ runs two phases; propose and commit. In the propose phase, $v_1$ obtain a sequence id for this message. It does so by collecting the logical clocks of n/2+1 replicas in the network (including itself), and taking the maximum timestamp, denoted $t'$. The sequence id of $m$ is $(t', v_1)$.  Then, $v_1$ starts the next phase by sending a commit message with the actual message and its sequence id (and it sends $m$ to itself as well).  On the other side, a node receiving a commit message buffers and  does not deliver it yet because an earlier message may be on its way (using the authors words, we say that the timestamp of $m$ is not *stable* yet). In order to ensure that a message timestamp is stable, each replica $v$ periodically exchanges  local data structures, called *attached* and *detached*, with every other replica in messages called *promises*. These structures gives hints of the local clocks of each replica. The actual implemenation of these data structures is out of context of this paper. They are a bit complex and can be improved. Anyways, based on the promise message, a node can decide whether a message can be delivered or remain buffered in such a way that guarantees that all nodes agree on the same order of delivered messages. 

Note how the propose phase is very similiar to Skeen's algorithm first phase. There is one important difference though. Replica $v_1$ reached out to only $n/2+1$ replicas instead of all replicas. We call this a *quorum*. Being a majority guarantees that $v_1$ shares at least one of its quorum replicas with another replica $v'$. If you form a subgraph where each node is connected to its quorum nodes, we will end up with a connected (directed) graph.  This would have been an improvement over Skeen's algorithm (that is, instead of sending $n$ messages in phase 1, we are sending here n/2+1 messages instead). The problem, however, is that the replicas must exhange the promise messages periodically to stabilize the committed messages timestamps. That's a periodic $O(n^2)$.

Given this description of Tempo, a following question should be: can we improve the  number of messages in Skeen's algorithm in the worst case and without changing its assumptions? I think the answer is no. More about this question in another occasion. 
</div>

<div class="aside" markdown="1">
**Ordering distributed transactions in Calvin**

Calvin is a distributed transaction execution layer that runs on top of any database, which can be as simple as a key-value database. The database is partitioned into multiple partitions. A distributed transaction reads and/or writes multiple partitions at the same time in an atomic manner (that is, either all operations pass or none). 



Assume we have two transactions $T_1$ and $T_2$ that are run at the same time.  Each transaction touches three partitions; $P_1$, $P_2$, and $P_3$. Assume that each partition is served by a different server. If two partition servers run $T_1$ and $T_2$ in a different order, the results should not be correct. Therefore, the order of transactions execution in each partition should be the same.  


Calvin uses physical clocks with batching to solve this challenge. The solution goes as follows. Each partition server has two components; a sequencer and a scheduler. A client sends its transaction to any sequencer. The sequencer buffers the transactions for a period of time (say 10ms), and send a batch of transactions to all schedulers. Each batch is assigned an epoch number calculated from a clock (that is somehow synchronized among all sequencers). The schedulers receive a transaction batch in a given epoch from all sequencers, and order them by some certain determinstic order. In here, we assume that if a transaction $T$ is sent by a sequencer in a given epoch, it must be received by all schedulers.  This allows all schedulers to build a global order for all the transactions. Each partition executes the transactions in that global order using transaction executors communicating with each others. 

<figure markdown="1">
  <img src="/assets/images/order_in_ds/calvin.png" alt="Calvin architecture">
  <figcaption>Calvin transactions executions in three partitions P1, P2, and P3 (which can also be seen as replicas). The sequencers broadcast their messages in epochs (based on a local physical clock), and the scheduler order the messages of each epoch from each sequencer using a determinstic order common to all schedulers. The transactions are executed in that generated order. </figcaption>
</figure>

<div class="todo-marker" markdown="1">
**Why distributed transactions executor in order?** Here is a simple distributed transaction. $T_1$ can be: ```p1.insert(m1), p2.insert(m1)```, whereas $T_2$ can be ```p1.insert(m2), p2.insert(m2)```. We would like `p1` and `p2` have the same order of messages `m1` and `m2`. 

**TODO: a more complex scenario**
</div>

</div>

<div class="aside" markdown="1">
**Stongly consistent read from any relpica in Aurora DSQL**

Very often when we want to speed up read latency in a replicated database, we go toward the path of reading from any replica. This usually leads to eventual consistency which is not always preferred. I will talk more about this issue later. But for now, I will describe how Aurora DSQL, a scalable SQL database designed by AWS, can achieve strongly consistent read from any replica. 

<figure markdown="1">
  <img src="/assets/images/order_in_ds/aurora_dsql_read_path.png" alt="Aurora DSQL read path">
  <figcaption>The read and write are initiated by a query processor. The query processor can reach out to any replica to read an object. The trick is the use of a local highly synchronized physical clock</figcaption>
</figure>


Let's assume for now that Aurora DSQL is not partitioned. The records are stored in replicated storage nodes. The records are stored in multi-version, meaning the updates are appended to a per-object log instead of updated after each write. Each object version is timestamped with a physical clock timestamp. The read is initiated by a query processor. It requests from any replica $s_i$ the version of an object $a$ given timestamp $t_s$. The replica returns the version of that object with maximum timestamp less than $t_s$. But there is an obvious issue here. How does the storage node knows that the returned object is actually the latest with respect to $t_s$? There could be some update on the way. The solution to this question in the write path.

<figure markdown="1">
  <img src="/assets/images/order_in_ds/aurora_dsql_write_path_1.png" alt="Aurora DSQL unsharded write path">
  <figcaption>write path in unsharded Aurora DSQL database</figcaption>
</figure>

The write path is quite simple too. The query processor will read all the data required to run its transaction or query locally. After the execution, it sends the results with a timestamp $t_q$ to a node called the *adjudicator*. This node will resolve any conflict that may arise from having another query processer sending its results at the same time. It then order the results of the query processors, and sends them with a timestamp $t_c$ in a persisent *journal*. The journal is a persistent log that stores the query processors results in order of the adjuducator $t_c$ and are later broadcast to all storage node replicas. Note the adjudicator is a sequencer, and the sequence id is the commit timestamp $t_c$. 

The adjudicator, however, sends timestamped periodic *heartbeats*. This is how the storage nodes know if it is up to date. If a storage node receives a read request for timestamp $t$, it should either ensure there a record or a heartbeat  with timestamp $t' > t$. 

**An important note**: Aurora DSQL notes that there could be problems caused by the drift in the local clocks (query processors and adjudicators clocks). If the drift is large, we may not get the strong consistency we are promised.

*A final note*: Aurora DSQL does shard its storage nodes and its adjudicators. Each adjudicator ends up with one journal. The adjudicators, however, may need to communicate with each others in order to resolve conflicts in transactions that spans multiple adjudicator shards. The sequencing algorithm remains roughly the same. 

</div>

## Locking and the ticketmaster sequencer 
Let's review the ticketmaster sequencer quickly. The client asks the sequencer for a sequence id that is monotically increasing. It uses that sequence id as a position to write in the log. 
This can lead to a hole in the log. Client $v_1$ sequence id is 123, client $v_2$ sequence id is 124, but client $v_2$ arrives to a replica $u$ before $v_1$'s. Hence, the replica $u$ must handle this. I then showed how time (physical or logical) - if used naively - does not help with the holes problem, and then discussed some smart algorithms that can be used to solve this problem. 

The holes problem can be eliminated if we use ticketmaster sequencer if the sequencer do not assign any sequence id until it is sure no one is writing. In the example above, client $v_1$ got sequence id 123. It intends to write in the replicas $u_1$ and $u_2$. Meanwhile, client $v_2$ asks the sequencer for a new id. The sequencer will reject this request until it ensures that $v_1$ completed its write operation. You probably guessed this already, it is a *lock*, a distributed lock. 

Locks in distributed systems have this reputations that they are hard to implement. That's true and false in my opinion. True in distributed systems where failures are common. False (or kind of false), because we do see locks in distributed systems in controlled environments (e.g., your OS and processor). 

<div class="aside" markdown="1">
// side note. TODO
There was a famous debate between Klepmann (author of Designing Data Intensive Systems) and Sanflippo (better known as antirez and creator of Redis). 
</div>




Here is  a scenario that shows how disitributed locks are hard to implement. In this section, we will assume an assymetric network (clients-replicas network).  
	1. Client $v_1$ acquires the lock to write a message $m$ in replicas $u_1$ and $u_2$. 
	2. Message $m$ arrives on time to $u_1$. 
	3. Message $m$ is too slow to arrive to $u_2$. 
	4. Client $v_2$ cannot acquire the lock (i.e., a new sequence id), because it is not yet released. 
	
What should we do in this situation? should we assume the message to $u_2$ is lost? if yes, what should we do with the $m$ that arrived to $u_1$? How long should we wait? and in top of that, how does the sequencer knows that the write to all replicas was successful? the more replicas we add, the more complex the scenario becomes. 

This specific scenario is solved using a *two-phase commit* protocol. The sequencer is the coordinator. It is a special node in the system. It goes as follows:
  1. The client sends its request to the coordinator in a PREPRARE message. 
  2. The coordinator forwards the message to the replicas, and awaits acks for a specific time. 
  3. A replica receiving PREPARE stores the message in its buffer, and reply with ack. 
  4. If coordinator received ack from all clients within the specified time, it sends COMMIT message. Otherwise, it sends DISCARD. 
  5. A replica reciving COMMIT will commit the corresponding message (i.e., received in PREPARE). The replica will discard the corresponding message if it received DISCARD. 

That's just a glorified pass-thru sequencer with timeout (and possibility of failure). I want to avoid this. Specifically, I want to avoid having a designated node. 

  1. *Leader election*: we elect one of the replicas as a coordinator. 
		- I want to avoid this solution. It is using the "special" node I want to avoid. In addition to that, it creates new problem. How does the nodes handle changing leaders? That's a problem I will discuss in later sections (when starting to include failures). 

  2. *Two phase locking* (run by the client): A client locks each replica. Once it has done for this for all, the client can work as a coordinator.

Note: two-phase locking, two-phase commit, or both? it doesn't matter in this context. The real problem is handling clients competing over the same locks. Here are the two main scenarios: 

  1. *Deadlock*: client $v_1$ acquire $u_1$, client $v_2$ acquire $u_2$. Client $v_1$ now wants to acquire $u_2$, while $v_2$ wants to acquire $u_1$. No progress. We get in deadlock. This is the naive 2PL. 
  2. *Livelock*: client $v_1$ acquire $u_1$, client $v_2$ acquire $u_2$. Client $v_1$ now wants to acquire $u_2$ finds that it was locked by $v_2$. Client $v_1$ releases all locks. Client $v_2$ may do the same thing. Both clients start over using the same sequence of events. No progress, we get in a livelock. This S2PL (TODO: review). 
	
To solve deadlock, we created a livelock. How to solve Livelock? 
	- *Ordered acquisition of locks*: it is assumed that the clients have the IDs of all replicas. A client must acquire the replicas in order. This is a solution we find very often in concurrent programming. 
		- but if this is the case, then it is sufficient to acquire the first ranked replica. In the context of topics related to this blog post (i.e., atomic broadcasting, replication, etc ...), I hardly found this solution used. 
	- *Randomized backoff*. A client must wait a random time before start over again. This is the most common solution in this context. 

<div class="aside" markdown="1">
side note: smarter startegies (that unfortunatly do not works as expected in distributed networks with failures). 
</div>



### Distributed Mutual Exclusion algorithms: 
Let's consider the symmetric network model now. All nodes are replicas. A client wanting to write should contact any replica $u_1$. Replica $u_1$ should acquire the locks of all other replicas. This is a *distributed mutual exclusion* problem. One of the first solution of this problem is due to Lamport. It uses logical clocks in a way similiar to Skeen's and AW's algorithms. It precedes these algorithms. 

The algorithm goes as follows: 

1. Upon being requested to acquire a lock, a replica $u_i$ does the following: 
	- ts = ts + 1   // update local logical clock. 
	- send REQUEST(ts, u_i) to all replicas including itself.   // important note: including itself.

2. Upon reception of REQUEST(ts_i, u_i) at replica u_j: 
	- ts = max(ts, ts_i) + 1 	// update local logical clock. 
	- insert (ts_i, u_i) to min priority queue *requests*. 
	- send REPLY(ts, u_j) to all replicas. 

3. Upon reception of REPLY(ts_j, u_j) at replica u_i: 
	- ts = max(ts, ts_j) + 1 
	- insert (ts_j, u_j) to min priority queue *requests*. 
	
A replica $u_i$ can acquire the lock if $(ts, u_i)$ is the minimum entry in *requests* and there is an entry $(_, u_j)$ from each other replica $u_j$. 
A replica $u_i$ can release the lock by sending a RELEASE message. Each receiving replica will remove the minimum entry of $u_i$ in its requests queue. 


It is guaranteed that at most one replica can have the lock at any time, assuming the channels are FIFO. Here is an example to show how it goes. Assume we have 4 nodes; $u_1, .., u_4$. Let's assume node $u_1$ sents a request $(42, u_1)$. It received back replies from $u_2$ and $u_3$. Both $u_2$ and $u_3$ were not requesting. They just sent back REPLY with a timestamp that must be larger than 42. $u_1$ cannot make a decision, it must wait for a message from $u_4$ in its requests queue. This can be either: 
  1. A REPLY:  which means $u_4$ was not planning to acquire the lock, and hence the timestamp is larger than 42, which also means that $u_1$ will finally acquire the lock. 
  2. A REQUEST: which means $u_4$ was on its way to request the lock. The timestamp can either be equal, larger, or smaller than 42. Depending on that timestamp; $u_4$ may acquire the lock or $u_1$. 
		- in any case, $u_4$, according to this algorithm, will send a REPLY to $u_1$ request which will have a timestamp larger than 42. But that doesn't make much of a difference in this specific scenario. 


That's a very nice algorithm. Lamport did not seems to spend too much time optimizing it. It was an example of an application of the logical clocks that Lamport defined (i.e., Lamport clocks). There is a nice optimization (that reduces the number of messages exchanged). It is due to Ricart-Agrawala and it goes as follow. First. A node/replica can be in 3 states; idle, critical section, acquire. A node requesting the lock sends a timestamped REQUEST message (as before). A replica $u_j$ receiving a REQUEST from $u_i$ will: 

  1. if $u_j$ is in a critical section: buffer the REQUEST and don't reply. 
  2. if $u_j$ is requesting the lock, but it started before $u_i$: buffer the REQUEST and don't reply. 
	3. otherwise: reply with REPLY.
	
A replica receiving REPLY from all other replicas can finally acquire the lock. After it release the lock, it can finally send any pending REPLY messages. 



  
    

## Summary

Wrap up your post here.
