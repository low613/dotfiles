# Back up before a rebuild, then download it again

A one-off copy of the home folder to S3 with [restic](https://restic.net),
which encrypts everything before it is uploaded. `backup-excludes.txt` lists
what is left out (caches and other things that can be downloaded again).

The copy includes SSH keys, GPG keys and saved logins, so use a bucket in an
account you are allowed to put them in.

**Without the restic password the backup cannot be opened.** Save the whole
`restic.env` file below in your password manager, and check you can open the
password manager from another device before wiping anything.

## 1. Make the bucket and its key

Replace `BUCKET` with a name nobody else uses, and the region if needed.
Each of these changes your AWS account.

Create the bucket (new buckets are private by default):

```sh
aws s3api create-bucket --bucket BUCKET --region ap-southeast-2 --create-bucket-configuration LocationConstraint=ap-southeast-2
```

Create a user for restic:

```sh
aws iam create-user --user-name restic-rebuild --region ap-southeast-2
```

Let that user use this bucket and nothing else:

```sh
aws iam put-user-policy --user-name restic-rebuild --policy-name restic-bucket --region ap-southeast-2 --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:ListBucket","s3:GetBucketLocation"],"Resource":"arn:aws:s3:::BUCKET"},{"Effect":"Allow","Action":["s3:GetObject","s3:PutObject","s3:DeleteObject"],"Resource":"arn:aws:s3:::BUCKET/*"}]}'
```

Create its access key. This prints a secret, shown only once:

```sh
aws iam create-access-key --user-name restic-rebuild --region ap-southeast-2 --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text
```

## 2. Save the settings

Create a file only you can read, and open it:

```sh
install -m 600 /dev/null ~/restic.env
nano ~/restic.env
```

Fill in this. For the password, use a long one from your password manager:

```sh
export RESTIC_REPOSITORY='s3:https://s3.ap-southeast-2.amazonaws.com/BUCKET'
export RESTIC_PASSWORD='...'
export AWS_ACCESS_KEY_ID='...'
export AWS_SECRET_ACCESS_KEY='...'
export AWS_DEFAULT_REGION='ap-southeast-2'
```

Copy the finished file into your password manager as a secure note.

## 3. Back up

Quit T3 Code, Codex, Claude, opencode, browsers, Thunderbird and running VMs
first: files that change during the copy can be saved in a broken state. Then,
in a new terminal in this repo:

```sh
source ~/restic.env
restic init
restic backup ~ --tag home --exclude-file backup-excludes.txt --exclude-caches
```

If it is interrupted, run the `restic backup` line again; what was already
uploaded is not sent twice. "At least one source file could not be read" means
the backup was saved without the files it lists, so check none of them matter.

### Data outside the home folder

Docker volumes (local databases) are not in the home folder. To keep them,
stop Docker and back them up as root:

```sh
sudo systemctl stop docker.service docker.socket
sudo bash -c '. /home/YOU/restic.env && restic backup /var/lib/docker/volumes --tag docker'
```

Add any other folders you need to the same command, such as `/var/lib/mysql`,
`/var/lib/postgres` or `/var/lib/libvirt/images`.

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

1. Install restic: `sudo apt install restic` (Ubuntu) or
   `sudo pacman -S restic` (Arch).
2. Recreate `~/restic.env` from your password manager, as in step 2.
3. Download the main folders to where they were:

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

4. Update `~/dotfiles` with `git pull` and run the playbook as described in
   the [README](README.md#bootstrap).
5. Run `npm install` or similar in projects as you need them.

Get anything else when you need it. To look for a file, then download a folder
into `~/restored`:

```sh
restic find --tag home 'part-of-name*'
restic restore "latest:$HOME/Downloads" --tag home --target ~/restored/Downloads
```

Avoid downloading all of `~/.config` over the new one: it would replace the
settings the playbook sets up. Take single folders from it instead.

Docker volumes, if you backed them up, go back with Docker stopped:

```sh
sudo systemctl stop docker.service docker.socket
sudo bash -c '. /home/YOU/restic.env && restic restore latest --tag docker --target /'
sudo systemctl start docker.service
```

## 6. Delete the backup

Once you are sure you have everything, delete the bucket and all its contents.
This cannot be undone:

```sh
aws s3 rb s3://BUCKET --force --region ap-southeast-2
```

Then delete the `restic-rebuild` user and its access key in the IAM console,
and delete `~/restic.env`.
