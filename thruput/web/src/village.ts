// Generated from village.spec.xdr - Village interface v0.1.0
// DO NOT EDIT. Re-run codegen to update.

import * as __gh_protocol from "@thruputchain/protocol";
import * as __gh_protocol_utils from "@thruputchain/protocol/utils";
import * as __gh_contract_spec from "@thruputchain/contract-spec";
import * as __gh_client_contract from "@thruputchain/client/contract";

const __gh_s = __gh_contract_spec.contractSpecString;

const __gh_entrypoints = {
  Village: {
    v0_1: {
      built: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("561f87259c7f3062")),
      claimCoins: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("114114ea85d71a74")),
      coinsOf: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("b6f7488b9f18b869")),
      donate: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("06af65322def076e")),
      donatedBy: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("a927f2a76415e309")),
      initialize: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("5712b505e9ddc60e")),
      left: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("b6b459943c3709ba")),
      potClaim: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("9e089ce62ca5d442")),
      potOf: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("d0b022eaca6b388a")),
      potOut: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("1791a72411ab5ee3")),
      potPut: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("67e468c34db880ef")),
      potTotal: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("6b5ea41553e10841")),
      raised: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("9d340c546fcf8a2b")),
      termDeposit: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("60bb9667f90550ab")),
      termOf: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("98ae4df5166edab5")),
      termWithdraw: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("fd69ffc7509c7976")),
    },
  },
} as const;

export namespace village {

  export namespace v0_1 {

    export namespace implementation {

      export type VillageError = 1n | 2n | 3n | 4n | 5n | 6n | 7n | 8n | 9n;

      export interface Donated extends __gh_client_contract.DecodedContractEvent<
        "Donated",
        { "work": bigint },
        { "amount": bigint }
      > {}

      export interface DonatedFilter {
        "work"?: __gh_client_contract.ContractEventFilterValue<bigint>;
      }

      export interface PotMoved extends __gh_client_contract.DecodedContractEvent<
        "PotMoved",
        { "work": bigint },
        { "amount": bigint; "locked": boolean }
      > {}

      export interface PotMovedFilter {
        "work"?: __gh_client_contract.ContractEventFilterValue<bigint>;
      }
    }
  }
}

export namespace Village {

  export namespace v0_1 {

    export interface BuiltArgs {
      work: bigint;
    }
    export type BuiltResult = boolean;

    export type ClaimCoinsArgs = void;
    export type ClaimCoinsResult = void;

    export interface CoinsOfArgs {
      who: __gh_protocol.ContractAddress;
    }
    export type CoinsOfResult = bigint;

    export interface DonateArgs {
      work: bigint;
      amount: bigint;
    }
    export type DonateResult = void;

    export interface DonatedByArgs {
      work: bigint;
      who: __gh_protocol.ContractAddress;
    }
    export type DonatedByResult = bigint;

    export type InitializeArgs = void;
    export type InitializeResult = void;

    export interface LeftArgs {
      work: bigint;
    }
    export type LeftResult = bigint;

    export interface PotClaimArgs {
      work: bigint;
    }
    export type PotClaimResult = bigint;

    export interface PotOfArgs {
      work: bigint;
      who: __gh_protocol.ContractAddress;
    }
    export type PotOfResult = bigint;

    export interface PotOutArgs {
      work: bigint;
      amount: bigint;
    }
    export type PotOutResult = void;

    export interface PotPutArgs {
      work: bigint;
      amount: bigint;
    }
    export type PotPutResult = void;

    export interface PotTotalArgs {
      work: bigint;
    }
    export type PotTotalResult = bigint;

    export interface RaisedArgs {
      work: bigint;
    }
    export type RaisedResult = bigint;

    export interface TermDepositArgs {
      amount: bigint;
    }
    export type TermDepositResult = void;

    export interface TermOfArgs {
      who: __gh_protocol.ContractAddress;
    }
    export type TermOfResult = bigint;

    export interface TermWithdrawArgs {
      work: bigint;
    }
    export type TermWithdrawResult = bigint;

    export type DeclaredException =
      {
        kind: "declared";
        name: "VillageError";
        selector: 0x60a25064a17142e0n;
        value: __gh_codegen.village$v0_1$implementation$VillageError;
      };
    export type Exception = __gh_client_contract.ContractException<DeclaredException>;
  }
}

export const spec: __gh_client_contract.ContractSpec = {
  interfaces: [
    {
      name: __gh_s("Village"),
      vers: __gh_s("0.1.0"),
      throws: [
        { selector: 0x60a25064a17142e0n, ty: { v: __gh_contract_spec.ContractTypeKind.Named, named: { crate_name: __gh_s("village"), major: __gh_s("0.1"), module_path: __gh_s("village::implementation"), declared: __gh_s("VillageError") } } },
      ],
      methods: [
        {
          name: __gh_s("built"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Bool },
          effect: null,
        },
        {
          name: __gh_s("claim_coins"),
          args: [
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("coins_of"),
          args: [
            { name: __gh_s("who"), ty: { v: __gh_contract_spec.ContractTypeKind.Address } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("donate"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
            { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("donated_by"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
            { name: __gh_s("who"), ty: { v: __gh_contract_spec.ContractTypeKind.Address } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("initialize"),
          args: [
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("left"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("pot_claim"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("pot_of"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
            { name: __gh_s("who"), ty: { v: __gh_contract_spec.ContractTypeKind.Address } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("pot_out"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
            { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("pot_put"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
            { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("pot_total"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("raised"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("term_deposit"),
          args: [
            { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("term_of"),
          args: [
            { name: __gh_s("who"), ty: { v: __gh_contract_spec.ContractTypeKind.Address } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("term_withdraw"),
          args: [
            { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
      ],
    },
  ],
  type_defs: [
    {
      v: __gh_contract_spec.ContractTypeDefKind.TypeDefEnum,
      enum_def: {
        name: { crate_name: __gh_s("village"), major: __gh_s("0.1"), module_path: __gh_s("village::implementation"), declared: __gh_s("VillageError") },
        variants: [
          { name: __gh_s("UnknownWork"), value: 1n },
          { name: __gh_s("AlreadyClaimed"), value: 2n },
          { name: __gh_s("AlreadyReady"), value: 3n },
          { name: __gh_s("OverPotCap"), value: 4n },
          { name: __gh_s("ZeroAmount"), value: 5n },
          { name: __gh_s("WorkFull"), value: 6n },
          { name: __gh_s("NotBuilt"), value: 7n },
          { name: __gh_s("AlreadyInTerm"), value: 8n },
          { name: __gh_s("NoTerm"), value: 9n },
        ],
      },
    },
  ],
  events: [
    {
      name: { crate_name: __gh_s("village"), major: __gh_s("0.1"), module_path: __gh_s("village::implementation"), declared: __gh_s("Donated") },
      signature: __gh_protocol.topic(__gh_protocol_utils.fromHex("32e520e4dd89649499b2446ca4eccbcf7db84746b842d653195cbb0b73687f92")),
      topics: [
        { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
      ],
      fields: [
        { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
      ],
    },
    {
      name: { crate_name: __gh_s("village"), major: __gh_s("0.1"), module_path: __gh_s("village::implementation"), declared: __gh_s("PotMoved") },
      signature: __gh_protocol.topic(__gh_protocol_utils.fromHex("8b8d659a991f58ae5a4f05bba6843cb62e1c33746f037745518ac1b9da312f95")),
      topics: [
        { name: __gh_s("work"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
      ],
      fields: [
        { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
        { name: __gh_s("locked"), ty: { v: __gh_contract_spec.ContractTypeKind.Bool } },
      ],
    },
  ],
};

const __gh_codecs = __gh_client_contract.createContractCodecContext(spec.type_defs);

export const Village = {
  v0_1: {
    built: __gh_client_contract.defineContractMethod<
      Village.v0_1.BuiltArgs,
      Village.v0_1.BuiltResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "built",
      publicName: "built",
      entrypoint: __gh_entrypoints.Village.v0_1.built,
      effect: spec.interfaces[0]!.methods[0]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[0]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[0]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    claimCoins: __gh_client_contract.defineContractMethod<
      Village.v0_1.ClaimCoinsArgs,
      Village.v0_1.ClaimCoinsResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "claim_coins",
      publicName: "claimCoins",
      entrypoint: __gh_entrypoints.Village.v0_1.claimCoins,
      effect: spec.interfaces[0]!.methods[1]!.effect,
      args: [
      ],
      returnType: spec.interfaces[0]!.methods[1]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    coinsOf: __gh_client_contract.defineContractMethod<
      Village.v0_1.CoinsOfArgs,
      Village.v0_1.CoinsOfResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "coins_of",
      publicName: "coinsOf",
      entrypoint: __gh_entrypoints.Village.v0_1.coinsOf,
      effect: spec.interfaces[0]!.methods[2]!.effect,
      args: [
        {
          abiName: "who",
          publicName: "who",
          type: spec.interfaces[0]!.methods[2]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[2]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    donate: __gh_client_contract.defineContractMethod<
      Village.v0_1.DonateArgs,
      Village.v0_1.DonateResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "donate",
      publicName: "donate",
      entrypoint: __gh_entrypoints.Village.v0_1.donate,
      effect: spec.interfaces[0]!.methods[3]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[3]!.args[0]!.ty,
        },
        {
          abiName: "amount",
          publicName: "amount",
          type: spec.interfaces[0]!.methods[3]!.args[1]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[3]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    donatedBy: __gh_client_contract.defineContractMethod<
      Village.v0_1.DonatedByArgs,
      Village.v0_1.DonatedByResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "donated_by",
      publicName: "donatedBy",
      entrypoint: __gh_entrypoints.Village.v0_1.donatedBy,
      effect: spec.interfaces[0]!.methods[4]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[4]!.args[0]!.ty,
        },
        {
          abiName: "who",
          publicName: "who",
          type: spec.interfaces[0]!.methods[4]!.args[1]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[4]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    initialize: __gh_client_contract.defineContractMethod<
      Village.v0_1.InitializeArgs,
      Village.v0_1.InitializeResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "initialize",
      publicName: "initialize",
      entrypoint: __gh_entrypoints.Village.v0_1.initialize,
      effect: spec.interfaces[0]!.methods[5]!.effect,
      args: [
      ],
      returnType: spec.interfaces[0]!.methods[5]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    left: __gh_client_contract.defineContractMethod<
      Village.v0_1.LeftArgs,
      Village.v0_1.LeftResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "left",
      publicName: "left",
      entrypoint: __gh_entrypoints.Village.v0_1.left,
      effect: spec.interfaces[0]!.methods[6]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[6]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[6]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    potClaim: __gh_client_contract.defineContractMethod<
      Village.v0_1.PotClaimArgs,
      Village.v0_1.PotClaimResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "pot_claim",
      publicName: "potClaim",
      entrypoint: __gh_entrypoints.Village.v0_1.potClaim,
      effect: spec.interfaces[0]!.methods[7]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[7]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[7]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    potOf: __gh_client_contract.defineContractMethod<
      Village.v0_1.PotOfArgs,
      Village.v0_1.PotOfResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "pot_of",
      publicName: "potOf",
      entrypoint: __gh_entrypoints.Village.v0_1.potOf,
      effect: spec.interfaces[0]!.methods[8]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[8]!.args[0]!.ty,
        },
        {
          abiName: "who",
          publicName: "who",
          type: spec.interfaces[0]!.methods[8]!.args[1]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[8]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    potOut: __gh_client_contract.defineContractMethod<
      Village.v0_1.PotOutArgs,
      Village.v0_1.PotOutResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "pot_out",
      publicName: "potOut",
      entrypoint: __gh_entrypoints.Village.v0_1.potOut,
      effect: spec.interfaces[0]!.methods[9]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[9]!.args[0]!.ty,
        },
        {
          abiName: "amount",
          publicName: "amount",
          type: spec.interfaces[0]!.methods[9]!.args[1]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[9]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    potPut: __gh_client_contract.defineContractMethod<
      Village.v0_1.PotPutArgs,
      Village.v0_1.PotPutResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "pot_put",
      publicName: "potPut",
      entrypoint: __gh_entrypoints.Village.v0_1.potPut,
      effect: spec.interfaces[0]!.methods[10]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[10]!.args[0]!.ty,
        },
        {
          abiName: "amount",
          publicName: "amount",
          type: spec.interfaces[0]!.methods[10]!.args[1]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[10]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    potTotal: __gh_client_contract.defineContractMethod<
      Village.v0_1.PotTotalArgs,
      Village.v0_1.PotTotalResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "pot_total",
      publicName: "potTotal",
      entrypoint: __gh_entrypoints.Village.v0_1.potTotal,
      effect: spec.interfaces[0]!.methods[11]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[11]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[11]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    raised: __gh_client_contract.defineContractMethod<
      Village.v0_1.RaisedArgs,
      Village.v0_1.RaisedResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "raised",
      publicName: "raised",
      entrypoint: __gh_entrypoints.Village.v0_1.raised,
      effect: spec.interfaces[0]!.methods[12]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[12]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[12]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    termDeposit: __gh_client_contract.defineContractMethod<
      Village.v0_1.TermDepositArgs,
      Village.v0_1.TermDepositResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "term_deposit",
      publicName: "termDeposit",
      entrypoint: __gh_entrypoints.Village.v0_1.termDeposit,
      effect: spec.interfaces[0]!.methods[13]!.effect,
      args: [
        {
          abiName: "amount",
          publicName: "amount",
          type: spec.interfaces[0]!.methods[13]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[13]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    termOf: __gh_client_contract.defineContractMethod<
      Village.v0_1.TermOfArgs,
      Village.v0_1.TermOfResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "term_of",
      publicName: "termOf",
      entrypoint: __gh_entrypoints.Village.v0_1.termOf,
      effect: spec.interfaces[0]!.methods[14]!.effect,
      args: [
        {
          abiName: "who",
          publicName: "who",
          type: spec.interfaces[0]!.methods[14]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[14]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    termWithdraw: __gh_client_contract.defineContractMethod<
      Village.v0_1.TermWithdrawArgs,
      Village.v0_1.TermWithdrawResult,
      Village.v0_1.DeclaredException
    >({
      interfaceName: "Village",
      interfaceVersion: "0.1.0",
      abiName: "term_withdraw",
      publicName: "termWithdraw",
      entrypoint: __gh_entrypoints.Village.v0_1.termWithdraw,
      effect: spec.interfaces[0]!.methods[15]!.effect,
      args: [
        {
          abiName: "work",
          publicName: "work",
          type: spec.interfaces[0]!.methods[15]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[15]!.return_type,
      throws: [
        {
          selector: 0x60a25064a17142e0n,
          name: "VillageError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
  },
} as const;

export const village = {
  v0_1: {
    implementation: {
      Donated: __gh_client_contract.defineContractEvent<
        "Donated",
        village.v0_1.implementation.Donated["topics"],
        village.v0_1.implementation.Donated["fields"],
        village.v0_1.implementation.DonatedFilter
      >({
        name: "Donated",
        signature: spec.events[0]!.signature,
        topics: [
          {
            name: "work",
            type: spec.events[0]!.topics[0]!.ty,
            representation: "u64",
          },
        ],
        fields: [
          { name: "amount", type: spec.events[0]!.fields[0]!.ty },
        ],
        codecs: __gh_codecs,
      }),
      PotMoved: __gh_client_contract.defineContractEvent<
        "PotMoved",
        village.v0_1.implementation.PotMoved["topics"],
        village.v0_1.implementation.PotMoved["fields"],
        village.v0_1.implementation.PotMovedFilter
      >({
        name: "PotMoved",
        signature: spec.events[1]!.signature,
        topics: [
          {
            name: "work",
            type: spec.events[1]!.topics[0]!.ty,
            representation: "u64",
          },
        ],
        fields: [
          { name: "amount", type: spec.events[1]!.fields[0]!.ty },
          { name: "locked", type: spec.events[1]!.fields[1]!.ty },
        ],
        codecs: __gh_codecs,
      }),
      VillageError: {
        "UnknownWork": 1n,
        "AlreadyClaimed": 2n,
        "AlreadyReady": 3n,
        "OverPotCap": 4n,
        "ZeroAmount": 5n,
        "WorkFull": 6n,
        "NotBuilt": 7n,
        "AlreadyInTerm": 8n,
        "NoTerm": 9n,
      },
    },
  },
} as const;

export type VillageEvent = village.v0_1.implementation.Donated | village.v0_1.implementation.PotMoved;

export function decodeEvent(__gh_event: { topics: globalThis.Uint8Array[]; data: globalThis.Uint8Array }): VillageEvent | null {
  return village.v0_1.implementation.Donated.decode(__gh_event) ?? village.v0_1.implementation.PotMoved.decode(__gh_event);
}

// The types the namespaces above refer to, under names no declaration can capture.
export namespace __gh_codegen {
  export type village$v0_1$implementation$VillageError = village.v0_1.implementation.VillageError;
}
