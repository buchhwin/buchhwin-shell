

## Install

One line. It clones the shell and installs what it needs: packages, fonts, the session
and the lock screen. It runs as you and asks for `sudo` only where it has to.

```sh
git clone https://github.com/buchhwin/buchhwin-shell.git && cd buchhwin-shell && ./install/bootstrap.sh --apply
```

Then log out, pick **buchhwin-shell** on the login screen, and you're in. A system without
a login screen (a minimal install that boots to a console) gets SDDM with the shell's login
theme and boots to it from then on (`graphical.target`); the installer says so. A login screen
in use stays.



## License

MIT. See [LICENSE](LICENSE).
