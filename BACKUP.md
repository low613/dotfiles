# Back up before a rebuild, then download it again

A one-off copy of the home folder to S3 with [restic](https://restic.net),
which encrypts everything before it is uploaded. `backup-excludes.txt` lists
what is left out (caches and other things that can be downloaded again).

The copy includes SSH keys, GPG keys and saved logins, so use a bucket in an
account you are allowed to put them in.

**Without the restic password the backup cannot be opened.** Save the whole
`restic.env` file below in your password manager, and check you can open the
password manager from another device before wiping anything.

In the commands below, replace `BUCKET` with a bucket name nobody else uses,
`PROFILE` with your AWS SSO profile, and the region if needed. The profile's
role must be able to create the bucket, and to list, read, write and delete
the objects in it.

## 1. Make the bucket

Sign in:

```sh
aws sso login --profile PROFILE
```

Create the bucket, which changes your AWS account (new buckets are private by
default):

```sh
aws s3api create-bucket --bucket BUCKET --profile PROFILE --region ap-southeast-2 --create-bucket-configuration LocationConstraint=ap-southeast-2
```

## 2. Save the settings

Add a local profile called `restic` that gets short-lived logins from your SSO
profile. This only changes your local AWS config. Restic can then get a new
login when the old one expires, so a long upload can outlast a single login:

```sh
aws configure set credential_process "aws configure export-credentials --profile PROFILE --format process" --profile restic
```

Create a file only you can read, and open it:

```sh
install -m 600 /dev/null ~/restic.env
nano ~/restic.env
```

Fill in this. For the password, use a long one from your password manager:

```sh
export RESTIC_REPOSITORY='s3:https://s3.ap-southeast-2.amazonaws.com/BUCKET'
export RESTIC_PASSWORD='...'
export AWS_PROFILE='restic'
export AWS_DEFAULT_REGION='ap-southeast-2'
```

Copy the finished file into your password manager as a secure note. Add your
SSO start URL, SSO region, account and role name to it: you need them to sign
in from the new machine.

## 3. Back up

Docker volumes (local databases) are not in the home folder. To keep them, stop
Docker and pack them into one file there first:

```sh
sudo systemctl stop docker.service docker.socket
sudo tar -cf ~/docker-volumes.tar -C /var/lib/docker volumes
sudo chown "$USER" ~/docker-volumes.tar
```

Do the same for anything else outside the home folder that you need, such as
`/var/lib/mysql`, `/var/lib/postgres` or `/var/lib/libvirt/images`.

Then quit T3 Code, Codex, Claude, opencode, browsers, Thunderbird and running
VMs: files that change during the copy can be saved in a broken state. In a new
terminal in this repo:

```sh
source ~/restic.env
restic init
restic backup ~ --tag home --exclude-file backup-excludes.txt --exclude-caches
```

If it is interrupted or your SSO session ends, sign in again and rerun the
`restic backup` line; most of what was already uploaded is not sent twice.
"At least one source file could not be read" means the backup was saved without
the files it lists, so check none of them matter.

## 4. Check it before wiping

Check the backup, downloading a tenth of it to verify the contents:

```sh
restic snapshots
restic check --read-data-subset=10%
```

Then download one real folder and compare it. No output from `diff` means it
matches:

```sh
restic restore "latest:$HOME/.ssh" --tag home --target /tmp/restore-test
diff -r ~/.ssh /tmp/restore-test
rm -r /tmp/restore-test
```

Wipe the machine only when all of this works and `restic.env` is in your
password manager.

## 5. Download it on the new machine

Use the **same username** as before. Claude, Codex and T3 Code file their
history under full paths such as `/home/you/work/project`.

Do this before running the playbook or opening any of those apps.

1. Install restic and the AWS CLI: `sudo apt install restic awscli` (Ubuntu) or
   `sudo pacman -S restic aws-cli-v2` (Arch).
2. Set up your SSO profile with the details from your password manager. This
   signs you in too:

   ```sh
   aws configure sso --profile PROFILE
   ```

3. Add the `restic` profile and recreate `~/restic.env`, as in step 2 of this
   guide.
4. Download the main folders to where they were:

   ```sh
   source ~/restic.env
   restic restore "latest:$HOME" --tag home --target ~ \
     --include /work --include /personal --include /dotfiles \
     --include /Documents --include /Pictures \
     --include /.claude --include /.claude.json \
     --include /.codex --include /.t3 --include /.local/share/opencode \
     --include /.ssh --include /.gnupg --include /.password-store \
     --include /.gitconfig
   ```

5. Update `~/dotfiles` with `git pull` and run the playbook as described in
   the [README](README.md#bootstrap).
6. Run `npm install` or similar in projects as you need them.

Get anything else when you need it. To look for a file, then download a folder
into `~/restored`:

```sh
restic find --tag home 'part-of-name*'
restic restore "latest:$HOME/Downloads" --tag home --target ~/restored/Downloads
```

Avoid downloading all of `~/.config` over the new one: it would replace the
settings the playbook sets up. Take single folders from it instead.

Docker volumes, if you packed them, go back once the playbook has installed
Docker. This overwrites files in volumes with the same name:

```sh
restic restore "latest:$HOME" --tag home --target ~ --include /docker-volumes.tar
sudo systemctl stop docker.service docker.socket
sudo tar -xpf ~/docker-volumes.tar --numeric-owner -C /var/lib/docker
sudo systemctl start docker.service
```

## 6. Delete the backup

Once you are sure you have everything, delete the bucket and all its contents.
This cannot be undone:

```sh
aws s3 rb s3://BUCKET --force --profile PROFILE --region ap-southeast-2
```

Then delete `~/restic.env`, and `~/docker-volumes.tar` if you made one.
