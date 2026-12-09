# ArchiveBot for Discord and Telegram

These bots let you use ArchiveBot from a Discord server or a Telegram group.
They take the same commands as the IRC bot and share its job queue, so you can
run them next to it or on their own.

Each bot accepts commands in two forms:

- **Slash commands:** `/archive`, `/status`, `/abort`, ... On Discord they are
  real application commands, with typed options and autocomplete. On Telegram
  they appear in the chat's command menu.
- **Prefix commands:** `!a https://example.com/`, `!status abc123`, ... These
  are typed exactly as on IRC, and every IRC alias works. The prefix can be
  changed with `--prefix`.

## Contents

- [Requirements](#requirements)
- [Install](#install)
- [Discord](#discord)
- [Telegram](#telegram)
- [Options](#options)
- [Commands](#commands)
- [Permissions](#permissions)
- [Notifications](#notifications)
- [How it works](#how-it-works)
- [Development](#development)

## Requirements

- Ruby 3.2 or newer.
- The ArchiveBot control node's **Redis**, the same one the IRC bot and the
  pipelines use.
- Its **CouchDB**, for ignore sets and user-agent aliases (see
  [INSTALL.backend](../INSTALL.backend)).

These bots do not need the old gems from the top-level `Gemfile`; they have
their own.

## Install

```bash
cd chatbots
```

```bash
bundle install
```

## Discord

### 1. Create the bot

1. Go to <https://discord.com/developers/applications> and click
   **New Application**.
2. Under **Bot**, click **Reset Token** and copy the token.
3. Still under **Bot**, turn on **Message Content Intent** if you want prefix
   commands (`!a ...`) to work in server channels. If you leave it off, start
   the bot with `--no-message-content`. Prefix commands then only work in DMs
   and when the message mentions the bot (`@ArchiveBot status`). Slash commands
   work either way.
4. Under **OAuth2 → URL Generator**, tick the `bot` and `applications.commands`
   scopes, then the **Send Messages**, **Send Messages in Threads** and
   **Read Message History** permissions. Open the generated URL to invite the
   bot to your server.

### 2. Run it

```bash
DISCORD_TOKEN=your-token bundle exec ruby discord_bot.rb \
  --voice-roles Archivists \
  --op-roles Moderators \
  --announce 123456789012345678
```

On startup the bot registers its slash commands. Global commands can take a
while to show up in Discord clients. Commands registered on a single server
appear at once, so for testing, pass the server's ID with `--guilds`:

```bash
DISCORD_TOKEN=your-token bundle exec ruby discord_bot.rb --guilds 112233445566778899
```

To copy server, channel, role and user IDs, turn on **Developer Mode** in
Discord (User Settings → Advanced) and right-click the item.

## Telegram

### 1. Create the bot

1. Message [@BotFather](https://t.me/BotFather), send `/newbot` and follow the
   prompts. Copy the token it gives you.
2. Add the bot to your group.
3. To use prefix commands (`!a ...`) in groups, either send `/setprivacy` to
   @BotFather and choose **Disable**, or make the bot a group administrator.
   Without that, Telegram only passes `/commands` to the bot. Slash commands
   always work.

### 2. Run it

```bash
TELEGRAM_TOKEN=your-token bundle exec ruby telegram_bot.rb \
  --voice-users alice,123456789 \
  --announce -1001234567890
```

The bot fetches updates by long polling, so it needs no public URL or webhook.
On startup it fills in the group's command menu.

To find a chat ID, add the bot to the chat, send a message, then open
`https://api.telegram.org/bot<TOKEN>/getUpdates` and look for `"chat":{"id":...}`.
Group and channel IDs are negative.

## Options

Options both bots take:

| Option | Default | Meaning |
|--------|---------|---------|
| `--token` | `$DISCORD_TOKEN` / `$TELEGRAM_TOKEN` | Bot token. Prefer the environment variable, so the token does not show up in `ps` |
| `--redis` | `$REDIS_URL` or `redis://localhost:6379/0` | ArchiveBot's Redis |
| `--db` | `$COUCHDB_URL` or `http://localhost:5984/archivebot` | ArchiveBot's CouchDB database |
| `--db-credentials` | `$COUCHDB_CREDENTIALS` | CouchDB `USER:PASSWORD` |
| `--schemes` | `http,https,ftp` | URL schemes that may be archived |
| `--prefix` | `!` | Prefix for prefix commands |
| `--op-users` | | User IDs or usernames that are always operators |
| `--voice-users` | | User IDs or usernames that may always queue and manage jobs |
| `--channels` | (everywhere) | Only answer in these channel or chat IDs |
| `--announce` | | Channel or chat IDs where pipelines connecting and disconnecting are announced |

Discord only:

| Option | Meaning |
|--------|---------|
| `--op-roles` | Role names or IDs whose members are operators |
| `--voice-roles` | Role names or IDs whose members may queue and manage jobs |
| `--guilds` | Register slash commands on these server IDs only, instead of globally |
| `--no-slash-commands` | Do not register slash commands on startup |
| `--no-message-content` | Do not request the privileged Message Content intent |

Telegram only:

| Option | Meaning |
|--------|---------|
| `--no-command-menu` | Do not set the command menu on startup |

Lists are comma-separated. Run either bot with `--help` to see all options.

## Commands

| Slash command | Prefix form | What it does |
|---------------|-------------|--------------|
| `/archive url [options] [url_file]` | `!a URL [--options]` | Archive a site, following links |
| `/archiveonly url [options] [url_file]` | `!ao URL [--options]` | Archive without recursion |
| `/status [target]` | `!status [JOB\|URL]` | Queue summary, or one job's status |
| `/abort job` | `!abort JOB` | Stop a job |
| `/ignore job pattern` | `!ig JOB PATTERN` | Skip URLs matching a regex |
| `/unignore job pattern` | `!ug JOB PATTERN` | Remove an ignore pattern |
| `/ignoreset job sets` | `!igset JOB SET,SET` | Add named ignore sets |
| `/ignorereports job on\|off` | `!igrep JOB on\|off` | Show or hide ignore reports |
| `/delay job min max` | `!d JOB MIN MAX` | Delay between requests (ms) |
| `/concurrency job level` | `!con JOB N` | Number of workers |
| `/yahoo job` | `!yahoo JOB` | No delay, many workers |
| `/expire job` | `!expire JOB` | Let a URL be archived again (operators) |
| `/explain job note` | `!explain JOB NOTE` | Note why a site is archived |
| `/whereis job` | `!whereis JOB` | Which pipeline runs the job |
| `/pending` | `!pending` | List queued jobs |
| `/help` | `!help` | List commands |

Setting `url_file` (or writing `!a < URL`) treats the URL as a text file that
lists the URLs to archive.

The archive options are the same as on IRC: `--ignore-sets=blogs,forums`,
`--no-offsite-links`, `--user-agent-alias=firefox`, `--explain="why"`,
`--delay=MS`, `--concurrency=N`, `--pipeline=NAME` and `--large`. See
[doc/commands.rst](../doc/commands.rst).

`/pending` and `/help` answer only you: on Discord as an ephemeral message, on
Telegram in your private chat with the bot. If you have never started a private
chat with the Telegram bot, the answer goes to the group instead.

## Permissions

The IRC bot checks channel modes: voiced users (`+v`) may queue and manage jobs,
and operators (`+o`) may also archive from URL lists, expire jobs, and queue
past five pending jobs. The chat bots map their own ranks onto those two levels.

| | Operator | Voiced |
|-|----------|--------|
| Discord | `--op-users`, members with **Administrator** or **Manage Server**, `--op-roles` | operators, `--voice-users`, `--voice-roles` |
| Telegram | `--op-users`, the group's owner and administrators | operators, `--voice-users` |

Anyone may use `status`, `whereis`, `pending` and `help`. Roles and group admin
rights only count in the server or group itself. In DMs, only the user lists
apply.

## Notifications

When a job finishes or is aborted, the bot posts in the channel or chat the job
was started from (in the same Telegram topic, for forum groups):

```
alice: Your job for https://example.com/ has finished.
```

The bot records where each job came from in the job's `started_in` field:
`discord:<channel id>` or `telegram:<chat id>` (or
`telegram:<chat id>/<topic id>` for a forum topic). IRC jobs keep the plain
`#channel` name. The pipelines push every finished job onto one Redis list,
`finish_notifications`. Each bot, the IRC bot included, first sorts that list
onto `finish_notifications:irc`, `:discord` and `:telegram` with one atomic Lua
script ([`lib/finish_notification_router.rb`](../lib/finish_notification_router.rb)),
then reads only its own list. That way the bots never take each other's
notifications, whichever of them are running.

**Upgrading an existing IRC deployment:** deploy the updated `bot/` and `lib/`
before you start a Discord or Telegram bot. An older IRC bot would pop
`finish_notifications` itself and try to post Discord and Telegram
notifications to IRC.

Pipelines connecting and disconnecting are announced in the `--announce`
channels, as the IRC bot announces them in its channels.

## How it works

```
Discord message / slash command ─┐
                                 ├─▶ "!command args" ─▶ CommandRouter ─▶ Brain ─▶ Redis
Telegram message / bot command ──┘        (same patterns as bot/bot.rb)      │
                                                                             ▼
                        Context buffers Brain's replies, then sends them in one go
```

- `Brain` (`bot/brain.rb`) holds all of ArchiveBot's command logic, and the chat
  bots use it unchanged. It was written for Cinch IRC messages, so each platform
  wraps a command in a `Context`
  ([`lib/archivebot_chat/context.rb`](lib/archivebot_chat/context.rb)). The
  context offers the few message methods Brain calls (`safe_reply`,
  `user.nick`, `channel.opped?`, ...).
- Every command form is rewritten to the IRC text form. `/archive url:X` and
  `/a@ArchiveBot X` both become `!archive X`, which
  [`CommandRouter`](lib/archivebot_chat/command_router.rb) matches with the IRC
  bot's own patterns. The slash commands are defined in
  [`commands.rb`](lib/archivebot_chat/commands.rb).
- Replies are buffered and sent as few messages as possible, split at 2,000
  characters on Discord and 4,096 on Telegram. Slash commands are deferred first,
  because Discord expects an answer within three seconds.
- Echoed user input never pings anyone on Discord: `@everyone` and role or user
  mentions are turned off in every message the bot sends.
- [`CouchdbClient`](lib/archivebot_chat/couchdb_client.rb) makes the two
  CouchDB lookups Brain needs over plain HTTP. The IRC bot's client depends on
  gems that no longer install on current Ruby.
- The Telegram client ([`telegram/api.rb`](lib/archivebot_chat/telegram/api.rb))
  is a small `Net::HTTP` wrapper. Discord uses
  [discordrb](https://github.com/shardlab/discordrb).

## Development

```bash
bundle exec rspec
```

The specs use a real Redis for the command and notification tests: database 15
of `TEST_REDIS_URL` (default `redis://localhost:6379/15`), which is flushed
before each example. Without a Redis those examples are skipped. To run one for
the tests:

```bash
redis-server --port 6390 --save '' --daemonize yes
```

```bash
TEST_REDIS_URL=redis://localhost:6390/15 bundle exec rspec
```

Discord and Telegram themselves are replaced by fakes in the specs. Nothing in
the suite connects to either service.
