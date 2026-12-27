# Security

## Reporting

Report a vulnerability privately, through GitHub's private vulnerability reporting: "Report a vulnerability" on the repository's
Security tab. Please do not open a public issue for one.

If you find real data here that its owner has not published, report it the same way. Say where it is, what class it is (a serial,
an address, a credential, a name), its length and its shape. Never include the value: a report that quotes it spreads it.

## Supported versions

Only the newest commit of `main` is supported.

## Scope

The machines and the labs are for tests on a computer of your own. Their logins, tokens and certificates are examples that
everybody can read, or are made anew at each start. They listen on 127.0.0.1 alone. Do not put them on a network that others
use.

These are vulnerabilities:

- A port of a machine or a lab that can be reached from another computer.
- A lab that changes something on your computer outside of its containers, or leaves something there after
  `docker compose down -v`.
- A download that is not held to a version or a checksum where its project offers one.

A vulnerability of a simulated BMC is [tyto](https://github.com/sineferro/tyto)'s, and one of the rack or the network around it is
[parliament](https://github.com/sineferro/parliament)'s. One of a tool in a lab is that tool's project's.
