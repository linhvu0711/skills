# A health ticket joins finds by what they change, up to XL

A health run grouped finds into tickets only when each find was XS or S and the ticket stayed M or smaller. An audit-architecture run on 2026-12-03 then made 18 tickets from 18 finds, with two or three tickets on the same file. Now finds that change the same files or the same module share a ticket, and the ticket stays XL or smaller, the limit of an epic child. The models that build a ticket can hold work of that size, and fewer tickets mean fewer PRs that change the same file.
