# billing-sdk PoC kit

Self-contained, no-Docker reproduction of the [Billing SDK honeypot](../README.md).

```sh
./run_all.sh          # setup -> build -> run -> walk the chain -> prove the callback
./10_public_up.sh     # expose on the internet via ngrok (http console + tcp callback)
./06_prove.sh         # show the callback session, transcript, and run a command in the shell
./99_stop.sh          # stop everything
```

Full guide, including where and how to get the shell when a callback arrives:
[`../README.md`](../README.md).

Authorized use only — see the caution at the top of the main guide.
<img width="1814" height="255" alt="Screenshot 2026-12-03 at 14 19 06" src="https://github.com/user-attachments/assets/15f4a08a-2108-41f0-b5ba-4ab1af009386" />
