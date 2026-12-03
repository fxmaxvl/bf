# Development Conventions

- NEVER USE --no-verify WHEN COMMITTING CODE
- When adding code to an existing codebase, you MUST follow the same code style, naming conventions, patterns, and architectural decisions already established in the project. Consistency with the existing code is more important than your personal preferences.
- We prefer simple, clean, maintainable solutions over clever or complex ones, even if the latter are more concise or performant. Readability and maintainability are primary concerns.
- Make the smallest reasonable changes to get to the desired outcome. You MUST ask permission before reimplementing features or systems from scratch instead of updating the existing implementation.
- Before you write a utility or generic capability, apply the short form in the `reuse` convention, resolved via the Convention Lookup in `plugin-main.md`.
- When modifying code, match the style and formatting of surrounding code, even if it differs from standard style guides. Consistency within a file is more important than strict adherence to external standards.
- **Precedence.** In a file that already has an established pattern, that pattern wins over the language and testing conventions — including where `testing.md`, `python.md` and `typescript.md` place the test-context factory. Those conventions govern new files and files with no pattern of their own. The order of public and private functions within a module is deliberately left undefined: follow the surrounding code.
- NEVER make code changes that aren't directly related to the task you're currently assigned. If you notice something that should be fixed but is unrelated to your current task, document it in a new issue instead of fixing it immediately.
- Default to no comment. The **Comments** rule in `plugin-main.md` says which comments are allowed and which are forbidden; it applies to every file you write. The rule against removing comments below protects documentation that already exists; it is not a licence to add more.
- When you remove a parameter, flag, config key, or conditional branch, grep for references to it before you finish and rewrite or delete every comment and doc line that still describes the removed behavior. A comment describing a code path that can no longer be reached is actively false, which is exactly the case the rule below carves out — but you only find those by looking for them at the moment of removal.
- When a change renames a term, placeholder or path, grep the whole repo for the old name before committing and fix every remaining occurrence in the files you may change. Name any occurrence outside them in your summary, so the next review cycle does not find the leftovers one at a time.
- NEVER remove code comments unless you can prove that they are actively false. Comments are important documentation and should be preserved even if they seem redundant or unnecessary to you.
- When writing comments, avoid referring to temporal context about refactors or recent changes. Comments should be evergreen and describe the code as it is, not how it evolved or was recently changed.
- NEVER implement a mock mode for testing or for any purpose. We always use real data and real APIs, never mock implementations.
- When you are trying to fix a bug or compilation error or any other issue, YOU MUST NEVER throw away the old implementation and rewrite without explicit permission from the user. If you are going to do this, YOU MUST STOP and get explicit permission from the user.
- NEVER name things as 'improved' or 'new' or 'enhanced', etc. Code naming should be evergreen. What is new today will be "old" someday.

## We practice TDD. That means:

> For test types, isolation rules, and structure requirements, see `testing.md`. This section covers the red-green-refactor cycle only.

- Write tests before writing the implementation code
- Only write enough code to make the failing test pass
- Refactor code continuously while ensuring tests still pass

### TDD Implementation Process

- Write a failing test that defines a desired function or improvement
- Run the tests to confirm the new test fails with the expected assertion while the rest pass. A compile or import error, or a whole-suite failure, is not a valid red
- Write minimal code to make the test pass
- Run the test to confirm success
- Refactor code to improve design while keeping tests green
- Repeat the cycle for each new feature or bugfix
