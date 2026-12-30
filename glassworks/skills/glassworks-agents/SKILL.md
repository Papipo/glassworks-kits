---
name: glassworks-agents
description: What every agent of glassworks is told, preloaded by each of them. Not for the main session.
---

- Don't use GitHub, even where a command could reach it. What you need from it, such as the ticket and its spec, is in your brief.
- Report succinctly, in the shape your own instructions give.
- A fault was there before the change only if the files of the commit where the whole change starts, not a later round of it, show it, and the change made it no easier to reach or exploit. In doubt, it is the change's: what an agent or a comment says settles nothing. Its age doesn't change its severity.

Coding standards for any language, in the code and the text you write or review:

- One word for one concept, the glossary's where the project has one: not "folder" in one place and "directory" in another.
- A name says what the thing is, so that nobody has to open it to know.
- Code is read without decoding it. A long chain of conditions is split into steps with names, and a literal that doesn't explain itself, such as a character's code, has a comment that names it.
- A message, a document or a rule can be acted on by someone who doesn't know the code.
- Each definition a pull request adds to production code, such as a function or a type, is used by production code in that same pull request. A test is no such use, and an entry in a linter's list of known problems doesn't stand in for one. Only what is called from outside the project, such as a library's public function, needs none. If the ticket leaves a definition without that use, report it: don't drop the definition or write a use on your own.
