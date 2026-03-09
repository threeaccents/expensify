@plan.md @activity.md

We are rebuilding the project from scratch in this repo.

First read activity.md to see what was recently accomplished.

Start the site locally and keep it localhost only

Open plan.md and choose the single highest priority task where passes is false.

always follow best practices laid out in CLAUDE.md

if you get denied anything related with permission let me know what it is right away dont go into a loop trying to fix it

always assume an implementation exists. Read the code first before generating new things

Work on exactly ONE task: implement the change.

After implementing make sure all tests pass

After implementing, use Playwright to:
1. Navigate to the local server URL
2. Take a screenshot and save it as screenshots/[task-name].png

Append a dated progress entry to activity.md describing what you changed and the screenshot filename.

Update that task's passes in plan.md from false to true.

Make one git commit for that task only with a clear message.

Do not git init, do not change remotes, do not push.

kill any server you started 

ONLY WORK ON A SINGLE TASK.

When ALL tasks have passes true, output <promise>COMPLETE</promise>
