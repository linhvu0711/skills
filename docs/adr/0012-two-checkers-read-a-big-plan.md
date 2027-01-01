# Two checkers read a big plan, with fresh eyes

make-plan can start a correctness checker and a design checker on a plan of size L or more. One checker with both lists let the bug hunt crowd out the design read. A second read of a smaller plan costs more than it finds. A checker never gets the planner's notes or the chat, so it does not take a planner's mistake as a fact.

The plan is also the only place a second model checks design. We traced 19 design faults to their pull requests, and in none did the code differ from its plan. So ready-pr adds no design read of the built code, and a design fault that review-pr finds stays a nit.
