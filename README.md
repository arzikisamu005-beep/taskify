# Taskify - Task Bounty DAO

A decentralized work-for-reward system built on Stacks blockchain using Clarity smart contracts.

## Overview

Taskify is a Task Bounty DAO that enables decentralized task management with cryptocurrency rewards. Users can create tasks with bounties, workers can submit solutions, and task creators can approve work and distribute rewards. The system includes a reputation mechanism to build trust within the ecosystem.

## Features

### Core Functionality
- **Task Creation**: Create tasks with descriptions, deadlines, and STX bounty rewards
- **Work Submission**: Submit solutions to available tasks
- **Reward Distribution**: Automatic STX distribution upon task approval
- **Task Management**: Update task status, extend deadlines, cancel tasks
- **Reputation System**: Track user performance and build trust scores

### Smart Contracts
1. **task-bounty.clar**: Main contract handling task lifecycle and payments
2. **reputation-system.clar**: Manages user reputation scores and history

## Contract Architecture

### Task Bounty Contract
- Task creation with bounty escrow
- Work submission and approval workflow  
- Automatic reward distribution
- Task cancellation with refunds
- Admin functions for system management

### Reputation System Contract
- User reputation scoring (0-1000 scale)
- Completion rate tracking
- Quality score management
- Reputation-based task filtering

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing
- Basic understanding of Clarity smart contracts

### Installation

```bash
git clone <repository-url>
cd taskify
clarinet check
clarinet test
```

### Usage

#### Creating a Task
```clarity
(contract-call? .task-bounty create-task 
    "Build a web component" 
    "Create a React component for file uploads"
    u1440)  ;; 24 hours deadline
```

#### Submitting Work
```clarity
(contract-call? .task-bounty submit-work 
    u1 
    "Solution implemented with tests and documentation")
```

#### Approving Work
```clarity
(contract-call? .task-bounty approve-work u1 'SP1WORKER123...)
```

## Contract Functions

### Task Bounty Contract

#### Public Functions
- `create-task(title, description, deadline-hours)`: Create new task with bounty
- `submit-work(task-id, submission)`: Submit solution to task
- `approve-work(task-id, worker)`: Approve work and distribute rewards
- `cancel-task(task-id)`: Cancel task and refund bounty
- `update-task-deadline(task-id, new-hours)`: Extend task deadline

#### Read-Only Functions
- `get-task(task-id)`: Get task details
- `get-submission(task-id, worker)`: Get work submission
- `get-task-count()`: Total number of tasks
- `get-user-tasks(user)`: Tasks created by user

### Reputation System Contract

#### Public Functions
- `update-reputation(user, task-completed, quality-score)`: Update user reputation
- `set-user-bio(bio)`: Set user profile information

#### Read-Only Functions
- `get-reputation(user)`: Get user reputation score
- `get-user-stats(user)`: Get detailed user statistics
- `get-user-bio(user)`: Get user profile information

## Data Structures

### Task
```clarity
{
    id: uint,
    creator: principal,
    title: (string-utf8 100),
    description: (string-utf8 500),
    bounty: uint,
    deadline: uint,
    status: (string-ascii 20),
    worker: (optional principal),
    created-at: uint,
    completed-at: (optional uint)
}
```

### User Reputation
```clarity
{
    score: uint,           ;; 0-1000 reputation score
    tasks-completed: uint,
    total-earned: uint,
    completion-rate: uint,
    bio: (string-utf8 200)
}
```

## System Parameters

- **Minimum Bounty**: 1,000,000 ustx (1 STX)
- **Maximum Task Duration**: 30 days
- **Reputation Scale**: 0-1000 points
- **Initial Reputation**: 100 points for new users
- **Admin Fee**: 2% of bounty (for platform sustainability)

## Security Features

- Escrow system for bounty protection
- Only task creators can approve work
- Reputation requirements for high-value tasks
- Time-based task expiration
- Admin controls for emergency situations

## Testing

Run the test suite:
```bash
clarinet test
```

Test individual contracts:
```bash
clarinet check contracts/task-bounty.clar
clarinet check contracts/reputation-system.clar
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests: `clarinet test`
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Roadmap

- [ ] Multi-token support (SIP-010 tokens)
- [ ] Task categories and tags
- [ ] Dispute resolution mechanism
- [ ] Advanced reputation algorithms
- [ ] Integration with external verification systems

## Support

For questions and support, please open an issue on GitHub or contact the development team.

---

Built with ❤️ on Stacks blockchain using Clarity smart contracts.