

## Install

One line. It clones the shell and installs what it needs: packages, fonts, the session
and the lock screen. It runs as you and asks for `sudo` only where it has to.

```sh
git clone https://github.com/buchhwin/buchhwin-shell.git && cd buchhwin-shell && ./install/bootstrap.sh --apply
```

Then log out, pick **buchhwin-shell** on the login screen, and you're in. A login screen in use
stays; a system without one (a minimal install that boots to a console) starts the session
with `buchhwin-shell-session` from the console.



## License

MIT. See [LICENSE](LICENSE).
