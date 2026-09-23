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

Consider this problem in a distributed system. You have two nodes $u_1$ and $u_2$. Each of them sends a message to two other nodes $v_1$ and $v_2$. Node $u_1$ sends message $m_1$, whereas $u_2$ sends $m_2$.  We assume the time for a message to traverse a link is unpredictable. We can have a situation where the receiver node $v_1$ receives $m_2$ then $m_1$, whereas $v_2$ receives $m_1$ then $m_2$. In other words, both $v_1$ and $v_2$ received the messages in different order. This happens even if the links used in the network are FIFO (that is, if a $u$ sent two message $m_1$ to $m_2$ to $v$, them $v$ receives it in the same order they were sent). 


<div class="todo-marker">(TODO): add figure here.</div>

This behaviour causes problems in situations where receiving nodes are expected to behave similiarly. For example:

- **State machine replication**: the nodes $v_1$ and $v_2$ are running the same state machine starting at an initial state $s_0$. Each message is an event that move the machine to a new state. If the order of the messages is not the same, the end state may not be the same. 
    
- **Event sourcing**: both nodes are running *different* state machines. However, if the order of the messages is not the same, the state of the whole system is inconsistent and wrong. As an example, in a trading system, the messages are order create and update events. Node $v_1$ may be a trading engine, whereas $v_2$ may be an analytics system. Or a more popular example, in an event sourcing system, $v_1$ may update the database and $v_2$ notifies the users. 

Our aim therefore to guarantee that all nodes receives the messages in the same order, we call this a *total order*. Any order is accepted as long as it is the same for all nodes. This problem is called *total order broadcast*. 

The problem is not trivial. Its solutions are covered under various topics in distributed systems theory. Sometimes, its solutions are spread in system design papers (under many sections and paragraphs sometimes), or hidden under smart engineering decisions or optimization techniques. My aim here is to survey *ideas* to solve this problem and then show how practical (and sometimes theoritical) systems use these ideas (or combination of these ideas) to solve it. 

The first and most popular solution is discussed next; the *sequencer*. It comes under many variants. I will focus on this blog post on what I call the *pass-through sequencer*. Other posts will discuss other sequencer variants, and other approaches to solve this problem. 



## Definitions
Let's start with some terminologies first. The nodes where the messages are created are called the *clients* (e.g., $u_1$ and $u_2$). The nodes that receives the messages are called the *replicas*. I may sometimes refer to the replicas as *nodes*, specifically when the clients can be understood as external entities. Note that nodes can have multiple roles as will be clear later in this post. 

The sequence of messages received at any single replica is called a *log* or a *journal*. Our objective is to ensure that all replicas have eventually the same log. 

We assume that the network is *asynchronous*.  This means that the time it takes for a message to arrive from a sender to a receiver is unpredictable and unbounded. It may takes 1ms, 1 minute, or 100 years. We assume that a message may not arrive at all (i.e., the link failed to deliver the message). Unless otherwise mentioned, we assume that the links are FIFO. In practice, we assume the message delays are bounded. We consider a link failed to deliver a message if the delay is above a certain (perhaps variable) threshold. 

Message delays can cause the messages to arrive late, hence the replica logs may be different, but eventually equivalent. Message delivery failures cause the replica logs to be different. 

I will focus on failure-free environment in the first parts of this blog series. 




<div class="todo-marker">(Note: I don't like consistency definitions. In addition, we can start talking about these concepts when we star discussing Chain replication. It can be a side note.</div>


## The pass-through sequencer
In the pass-through sequencer approach, there should be a new node that serves as a sequencer. The clients sends their messages to the sequencer. The sequencer broadcasts its messages to all replicas. The sequencer can decide the order it wishes for sending the messages. Generally, the sequencer sends the messages according to the order it receives them. This will guarantee that all replicas receive the messages in the same order decided by the sequencer provided that the sequencer outgoing links are FIFO (e.g., TCP). 

 

<div class="todo-marker">(TODO) add figure.</div>

This solution suffers from two main issues. The throughput of the system is restricted by the sequencer, and the sequencer is considered a single point of failure. Despite this, this approach is the most popular in practice.  For now, I am only interested on problems raised from message delays. Failures (which is an extremly important topic) will be discuss in another post. 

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

In the first variant, the client broadcasts its message $\(m, \mathsf{id}(m)\)$ to all replicas, where $\mathsf{id}(m)$ is the message unique identifier. The client also sends $\mathsf{id}(m)$ to the sequencer, which assigns a sequence id $\mathsf{seq}(m)$ and broadcast it to the replicas. If all steps are succesful, the replicas receive $m$, $\mathsf{id}(m)$, and $\mathsf{seq}(m)$.  I will call this sequencer variant the *orderer sequencer*. In the second variant, which I will call the *ticketmaster sequencer*, the client asks the sequencer for a unique monitinacally increasing sequence numer for a message $m_1$, denoted $\mathsf{seq}(m_1)$. The client then broadcast $m_1$ and $\mathsf{seq}(m_1)$ to all replicas.  In both variants, a replica will commit (or, in distributed algorithms terms, *deliver*) the messages it receives based on the sequence ids. The unpredicatble message delays can complicate the implementation of this commit procedure. It becomes even more challenging when we start consider message transmission failures. Consider the following example in the ticketmaster sequencer. 

The first client broadcasted $(m_1, \mathsf{seq}(m_1))$. The second client broadcasted $(m_2, \mathsf{seq}(m_2))$. A replica $r$ received $(m_2, \mathsf{seq}(m_2))$ but not $(m_1, \mathsf{seq}(m_1))$. This situation is called a *hole* in the log. What should replica $r$ do in this case? 1) it can wait until $(m_1, \mathsf{seq}(m_1))$ is received. But for how long? this can be blocking the application unncessarily. 2) it can wait $(m_1, \mathsf{seq}(m_1))$ is received *or* a certain time thershold or deadline passes. But what happen if it receives $(m_1, \f(m_1))$ after that threshold passes? Should you ignore the $m_1$ totally at that level? what if some other replica received both $m_1$ and $m_2$? then the two replicas logs won't be consistent. How would you know that such consistency happened? and if you were able to detect this situation, how would you handle this inconsistency? or perhaps, how would you prevent such inconsistency from happening? The solutions to these problems often depend on the system we are dealing with and its priorities. Such solutions can be special-purpose sometimes and I won't spend too much on them. 

<div class="aside" markdown="1">
**The reorderer sequencer in Google File System** 

Google has a distributed file system called GFS, or **Google File System** []. A file consists from a sequence of fixed size chunks.  A chunk is replicated in a number of storage servers (or chunk servers). There is a centralized meta server that manages the mapping between chunks and files, and the mapping between the chunks and chunk servers. The write path goes as follow. The writer requests from the meta server to write in a file starting from a certain offset. The meta server calculate from the offset which chunk will be written. The meta server returns the chunk servers responsible for that chunk, and it assigns one of the chunk servers as a leader. The client broadcasts the data to all chunk servers. Upon the receipt of acknoweldgment for all of them, the client sends a request to the leader. The leader will assign a sequence number and sends it all its followers (i.e., other chunk servers). The leader sends acknoweldgment to the client. All chunk servers commit once they receive the sequence number (note: the leader sends it to itself). The master works as a reorderer sequencer. 

 There are two points I want to discuss here: 

  - The client does not send the data message to each chunk server. It sends the data message to the closest chunk server. That server will forward it to the *closest* chunk server. This goes on until all of the chunk servers receive the message. That's a chain. It is created from this closness function that Google designed. 


  - The leader chunk server commits its data message as soon as it creates the sequence number. It sends back an acknoweldgment to the client, and sends the sequence number to its followers. What happen if the sequence number never reach a followe because of a failure? Inconsistent replicas.  This is a design decision by GFS. It is not a problem. The leader can wait for the follower acknoweldgments before acknoweldging the client. This mechanism is called *synchronous master-backup replication* compared to the *asynchronous replication* employed by GFS. This is an important topic that I will have to talk more about it later when introducing failures, and specifically broadcasting with the existence of failures. 

</div>

<div class="aside" markdown="1">
**The ticketmaster sequencer in Carfu**

Carfu [] is one of the first large-scale implementations of a shared log. The system has high impact on distributed databases and cloud applications. The idea goes as follow. We want to use hundreds or thousands of flash disks (or flashes) to implement a shared log. We want to take advantage of the cost, performance, and properties of these flash disks. We partition the log under many flashes. Each responsible for a range of slots. A slot can either be empty or has an entry (a message in our terms). A slot can be written once only. The system overall allows the writer to append to the tail, and the readers to read $k$ slots from the tail.  Each range of slots is replicated. For example, flash $F_1$, $F_{101}$, $F_{201}$ may be responsible for the slots $[1000-1500)$, and $F_2$, $F_{102}$, $F_{202}$ are responsible for $[1500-2000)$. Each client has a map (or, projection) that maps the slot index to the flashes that store it. 

The client knows that a certain range belong to a certain flash. Therefore, it knows the flash that contains the log tail. The client, however, does not know the exact index of the tail slot. To solve this problem, Carfu has a sequencer (implemented as a light weight process in the network) that keep assign the sequence id to the writer before writing (i.e., a ticketmaster sequencer). There are two important features in Carfu that I want to discuss: 

1. There will be holes in the log in case of failure or delays since we are using a ticketmaster sequencer. Carfu has a a process that go through the holes and write a junk value on it if that hole isnt written for a specific duration of time. But what if that process wrote a junk in one replica, but not the other? 

2. Carfu states that the system will work without a sequencer. In such case, the client runs a global function to get a hint of where the tail may be. It attempts to write on that slot if it is empty. But what if two clients $v_1$ and $v_2$ got the same tail index $i$. $v_1$ wrote in slot $i$ in the replica flash $F_{42}$, while $v_2$ wrote in slot $i$ in flash $F_{142}$? 

In both problems above, we must use a total-order broadcast for replication. Carfu solution is to organize the replicas as a chain. The writes go to the chain head as in chain replication. 
</div>

## Can physical time be a ticketmaster sequencer? 
Assume the clients have access to a wall clock that is common to all. Instead of requesting a sequence id from the sequencer, the clients can use the wall clock time as the sequence id. The client with identifier $v$ broadcasts $m$ and $\mathsf{seq}(m) = (\f{clock}(m), v)$, where $\f{clock}(m)$ is the time of creating $m$. We append the node id $v$ to $\mathsf{seq}(m)$ to break the symmetry when two nodes creates two messages at the exact same time. The sequence id is monotincally increasing and can guarantee the same total order of messages at all replicas. Unfortunatley, this makes the *holes* problem more annoying. If a replica received $(m_x, \f{clock}(m_x), v)$, it cannot know without additional mechanisms or assumptions if there should be an earlier $(m_y, \f{clock}(m_y), u)$. Client $u$ may have sent a message with $\f{clock}(y) < \f{clock}(x)$ or may have not sent anything. Here are some minor modifications to make the wall clock works as a sequence id: 

  1. The time is divided into numbered *epochs*. An epoch can be 10ms, 1sec, or whatever we decide. A node can compute its current epoch from the wall clock. 
  2. A node must send to all replicas one message in each epoch. If it has nothing to send, it sends a null message. If it has more than one message, it combines them into one message. 
  3. Each replica, upon receiving a message from each client, commits the messages after sorting them according to some globally agreed on sorting function. 

This is called *epoch-based total-order broadcasting*. It is more practical than what it seems to be. We can find this algorithm used in []. 

<div class="todo-marker"> Find the paper that employs this solution </div>

## Locking and the ticketmaster sequencer 
We can avoid holes from systems that use the ticketmaster sequencer using the following idea. What if the sequencer knows that a client is in the process of broadcasting its message to all replicas? If the sequencer is aware of such client, it refuses to gives a new sequence id to any other client. In other words, the ticketmaster works as an *arbiterer*. And yes, this is a *lock*. 

It is not trivial to implement a lock in a distributed environment mainly because of failures. But algorithms that implement distributed locks are quite fun and have nice ideas. Let's discuss some of these algorithms first. I will consider a failure-free system for now. 

### The sequencer as a centralized lock manager 
The clients communicates with the sequencer using two functions: 
  
  1. ``acquire()``, which optionally returns a sequence id (monotinically increasing as usual and prefertably represents the tail log index)
  2. ``release()``, which informs the sequencer that the client successfully broadcasted its message. 

There are two states for the sequencer: 1) *idle*, and 2) *locked*. The ``acquire`` moves the sequencer state from *idle* to *locked*. The sequencer ignores ``acquire`` requests if it in *locked* state. A ``release`` request (from the client that locked the sequencer) will move the sequencer from *locked* to *idle*. 

Will we get holes in this algorithm? No, because we assumed failure-free client and replicas (i.e., the lock is release only after the broadcast is succesful). In fact, a replica will not receive a message with sequence id less than the maximum sequence id it already knows. 

Despite its failure-free nature, we do see this lock mechanism in many areas in distributed systems (and computer science in general). The side notes below discusses such systems: 

<div class="aside" markdown="1">
### Virtual memory TLB cache shootdown 

</div>

<div class="aside" markdown="1">
### Multiprocessors cache coherence protocols; MESI and its variants (the snooping variants)

</div>

<div class="aside" markdown="1">
### Collision Sensing Ethernet 

</div>

### Distributed locks algorithms


## Summary

Wrap up your post here.
