# ArchiveBot

> \<SketchCow> Coders, I have a question.<br>
> \<SketchCow> Or, a request, etc.<br>
> \<SketchCow> I spent some time with xmc discussing something we could do to make things easier around here.<br>
> \<SketchCow> What we came up with is a trigger for a bot, which can be triggered by people with ops.<br>
> \<SketchCow> You tell it a website. It crawls it. WARC. Uploads it to archive.org. Boom.<br>
> \<SketchCow> I can supply machine as needed.<br>
> \<SketchCow> Obviously there's some sanitation issues, and it is root all the way down or nothing.<br>
> \<SketchCow> I think that would help a lot for smaller sites<br>
> \<SketchCow> Sites where it's 100 pages or 1000 pages even, pretty simple.<br>
> \<SketchCow> And just being able to go "bot, get a sanity dump"

ArchiveBot crawls websites on request, writes what it finds to WARC files and
uploads them to the Internet Archive. You give it a URL in a chat; it queues a
job, a crawler picks the job up, and the bot tells you when it is done.

This fork lets you drive ArchiveBot from **Discord** and **Telegram** as well as
from IRC. All three front-ends share one job queue and the same command logic,
so a job queued on Discord can be checked on IRC or Telegram, and every user is
told about their job in the place they started it.

## Contents

- [How it fits together](#how-it-fits-together)
- [Chat front-ends](#chat-front-ends)
- [Commands](#commands)
- [Repository layout](#repository-layout)
- [Running the tests](#running-the-tests)
- [Local use](#local-use)
- [License](#license)
- [Acknowledgments](#acknowledgments)

## How it fits together

```
IRC ──────┐
Discord ──┼──▶ bot (Brain) ──▶ Redis job queue ──▶ crawler pipelines ──▶ archive.org
Telegram ─┘         ▲                                      │
                    └────────── finish notifications ◀─────┘
```

ArchiveBot has two major parts:

- **The control node** runs the chat bots, Redis, CouchDB (ignore sets and
  user-agent aliases), the dashboard and the bookkeeping programs. See
  [INSTALL.backend](INSTALL.backend).
- **The crawlers** ("pipelines") take jobs from the queue and do the web
  crawling with wpull. See [INSTALL.pipeline](INSTALL.pipeline).

Users talk to ArchiveBot by sending commands in a chat channel.

## Chat front-ends

| Front-end | Code | Commands | Who may queue jobs |
|-----------|------|----------|--------------------|
| IRC | [`bot/bot.rb`](bot/bot.rb) | `!a URL`, `!status`, ... | voiced (`+v`) and opped (`+o`) users |
| Discord | [`chatbots/discord_bot.rb`](chatbots/discord_bot.rb) | `/archive` slash commands and `!a URL` prefix commands | roles you choose, plus server admins |
| Telegram | [`chatbots/telegram_bot.rb`](chatbots/telegram_bot.rb) | `/archive` bot commands and `!a URL` prefix commands | users you list, plus group admins |

Run the IRC bot as before:

```bash
bundle exec ruby bot/bot.rb -s 'ircs://irc.example.net:6697' -c '#archivebot' -n ArchiveBot
```

The Discord and Telegram bots live in [`chatbots/`](chatbots/), with their own
Gemfile because they need a modern Ruby (3.2 or newer). Quick start:

```bash
cd chatbots && bundle install
```

```bash
DISCORD_TOKEN=... bundle exec ruby discord_bot.rb --voice-roles Archivists --op-roles Moderators
```

```bash
TELEGRAM_TOKEN=... bundle exec ruby telegram_bot.rb --voice-users alice,123456789
```

[`chatbots/README.md`](chatbots/README.md) covers creating the bot accounts,
permissions, every option, and how notifications are routed.

You can run any combination of the three bots against the same Redis.

## Commands

Every front-end understands the same commands. The full reference is in
[`doc/commands.rst`](doc/commands.rst) and online at
<https://archivebot.readthedocs.io/en/latest/>.

| Command | Aliases | What it does |
|---------|---------|--------------|
| `archive URL [options]` | `a` | Archive a site, following links recursively |
| `archive < URL` | `a <` | Archive every URL listed in a text file (operators only) |
| `archiveonly URL [options]` | `ao` | Archive a page (or a list with `ao < URL`) without recursion |
| `status [JOB\|URL]` | | Queue summary, or the status of one job |
| `abort JOB` | | Stop a job |
| `ignore JOB PATTERN` | `ig` | Skip URLs matching a regular expression |
| `unignore JOB PATTERN` | `ug`, `unig` | Remove an ignore pattern |
| `ignoreset JOB SET,SET` | `igset` | Add named sets of ignore patterns |
| `ignorereports JOB on\|off` | `igrep`, `igon`, `igoff` | Show or hide ignore reports |
| `delay JOB MIN MAX` | `d` | Set the delay between requests, in ms |
| `concurrency JOB N` | `con` | Set the number of workers |
| `yahoo JOB` | | No delay, many workers |
| `expire JOB` | | Let a finished URL be archived again (operators only) |
| `explain JOB NOTE` | `ex`, `reason` | Note why a site is being archived |
| `whereis JOB` | `w` | Show which pipeline runs a job |
| `pending` | | List queued jobs |
| `help` | | List commands (Discord and Telegram) |

Options for `archive` and `archiveonly` include `--ignore-sets=blogs,forums`,
`--no-offsite-links`, `--user-agent-alias=firefox`, `--explain="why"`,
`--delay=MS`, `--concurrency=N`, `--pipeline=NAME` and `--large`.

On IRC, put `!` before a command. On Discord and Telegram, use `/command` or the
prefix (`!` by default).

## Repository layout

| Path | Contents |
|------|----------|
| `bot/` | IRC bot and `Brain`, the command logic all front-ends share |
| `chatbots/` | Discord and Telegram bots |
| `lib/` | Jobs, Redis and CouchDB helpers shared by the bots and the cogs |
| `cogs/` | Background workers on the control node (job reaper, CouchDB recorder, ...) |
| `pipeline/` | The crawler (Python, seesaw and wpull) |
| `dashboard/` | Live web dashboard of running jobs |
| `plumbing/` | Log firehose and analysis tools |
| `viewer/`, `viewer2/` | Browsers for archived jobs on archive.org |
| `uploader/` | Uploads finished WARCs |
| `db/` | CouchDB design documents, ignore sets and user agents |
| `doc/` | User and admin documentation (Sphinx) |
| `spec/`, `test/` | Tests for the IRC bot, the libraries and the pipeline |

## Running the tests

IRC bot and libraries (needs the old gems in the top-level Gemfile):

```bash
bundle exec rake
```

Discord and Telegram bots (needs Ruby 3.2 or newer; the Redis examples use
database 15 of `TEST_REDIS_URL` and are skipped if no Redis is running):

```bash
cd chatbots && bundle exec rspec
```

Pipeline (as run in `.travis.yml`):

```bash
python3 -m nose pipeline/
```

## Local use

ArchiveBot was originally written as a set of separate programs for deployment
on a server. This means it has a poor distribution story. However, Ivan Kozik
(@ivan) has taken the ArchiveBot pipeline, dashboard, ignores and control
system and created a package intended for personal use. You can find it at
<https://github.com/ArchiveTeam/grab-site>.

## License

Copyright 2013 David Yip; made available under the MIT license. See
[LICENSE](LICENSE) for details.

## Acknowledgments

Thanks to Alard (@alard), who added WARC generation and Lua scripting to GNU
Wget. Wget+lua was the first web crawler used by ArchiveBot.

Thanks to Christopher Foo (@chfoo) for wpull, ArchiveBot's current web crawler.

Thanks to Ivan Kozik (@ivan) for maintaining ignore patterns and tracking down
performance problems at scale.

Other thanks go to the following projects:

- [Celluloid](http://celluloid.io/)
- [Cinch](https://github.com/cinchrb/cinch/)
- [CouchDB](http://couchdb.apache.org/)
- [discordrb](https://github.com/shardlab/discordrb)
- [Ember.js](http://emberjs.com/)
- [Redis](http://redis.io/)
- [Seesaw](https://github.com/ArchiveTeam/seesaw-kit)

### Special thanks

Dragonette, Barnaby Bright, Vienna Teng, NONONO.

The memory hole of the Web has gone too far.
Don't look down, never look away; ArchiveBot's like the wind.
