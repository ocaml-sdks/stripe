# The specification

`stripe.json` is Stripe's OpenAPI specification of its API,
`latest/openapi.spec3.sdk.json` in
[stripe/openapi](https://github.com/stripe/openapi), unmodified, at the
commit that `VERSION` names. It is the variant that Stripe generates its
own SDKs from: it has the v1 and v2 APIs, the schemas of the events
(`x-stripeEvent`) and Stripe's names for v2's methods
(`x-stripeOperations`). It leaves out a few dozen operations that the public
variant, `openapi.spec3.json`, has: most are older paths of operations
that it has under another path (`/v1/accounts/{account}/people` for
`persons`, `/v1/customers/{customer}/cards` for `sources`,
`/v1/balance/history` for `/v1/balance_transactions`,
`/v1/linked_accounts` for `/v1/financial_connections/accounts`), and a
few are not in Stripe's SDKs either (`/v1/issuing/settlements`,
`/v1/terminal/refunds`).

It is Copyright (c) 2011- Stripe, Inc., under the MIT License:

> Permission is hereby granted, free of charge, to any person obtaining a
> copy of this software and associated documentation files (the
> "Software"), to deal in the Software without restriction, including
> without limitation the rights to use, copy, modify, merge, publish,
> distribute, sublicense, and/or sell copies of the Software, and to
> permit persons to whom the Software is furnished to do so, subject to
> the following conditions:
>
> The above copyright notice and this permission notice shall be included
> in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
> OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
> MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
> IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
> CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
> TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
> SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

`../update-spec.sh` replaces it with a newer one.

The tests' fixtures `test/plan_created.json` and `test/customer.json`
come from [stripe-mock](https://github.com/stripe/stripe-mock), also
Copyright Stripe under the MIT License, and `test/v2_*.json` from the
samples of this specification.
