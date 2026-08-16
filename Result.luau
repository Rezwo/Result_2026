--!strict

export type SuccessfulResult<ReturnedValueTypes...> = {
	read Succeeded : true,
	read ReturnedValueCount : number,

	read GetReturnedValues : (
		SuccessfulOperationResult : SuccessfulResult<ReturnedValueTypes...>
	) -> ReturnedValueTypes...,
}

export type FailedResult<ErrorValueType = unknown> = {
	read Succeeded : false,

	read ErrorValue : ErrorValueType,
	read ErrorMessage : string,
	read ErrorTraceback : string?,
}

export type ResultWithError<
	ErrorValueType,
	ReturnedValueTypes...
> =
	SuccessfulResult<ReturnedValueTypes...>
	| FailedResult<ErrorValueType>

export type Result<ReturnedValueTypes...> =
	ResultWithError<
		unknown,
		ReturnedValueTypes...
	>

type SuccessfulResultStorage = {
	Succeeded : true,
	ReturnedValueCount : number,

	[number] : unknown,
}

type MutableFailedResultStorage = {
	Succeeded : false,

	ErrorValue : unknown,
	ErrorMessage : string,
	ErrorTraceback : string?,
}

const function GetReturnedValuesFromSuccessfulResult(
	SuccessfulOperationResult : SuccessfulResultStorage
) : ...unknown
	const ReturnedValueCount =
		SuccessfulOperationResult.ReturnedValueCount

	if ReturnedValueCount == 0 then
		return
	end

	if ReturnedValueCount == 1 then
		return rawget(
			SuccessfulOperationResult,
			1
		)
	end

	return table.unpack(
		SuccessfulOperationResult,
		1,
		ReturnedValueCount
	)
end

const SuccessfulResultMethods = table.freeze({
	GetReturnedValues =
		GetReturnedValuesFromSuccessfulResult,
})

const SuccessfulResultMetatable = table.freeze({
	__index = SuccessfulResultMethods,
})

const function GetSafeStringRepresentation(
	Value : unknown
) : string
	const ValueType = type(Value)

	if
		ValueType == "nil"
		or ValueType == "boolean"
		or ValueType == "number"
		or ValueType == "string"
	then
		return tostring(Value)
	end

	const StringConversionSucceeded, StringRepresentation =
		pcall(
			tostring,
			Value
		)

	if
		StringConversionSucceeded
		and type(StringRepresentation) == "string"
	then
		return StringRepresentation
	end

	return
		"<Unprintable "
		.. typeof(Value)
		.. " Value>"
end

const function CreateFailedResult<ErrorValueType>(
	ErrorValue : ErrorValueType,
	ErrorMessage : string,
	ErrorTraceback : string?
) : FailedResult<ErrorValueType>
	return {
		Succeeded = false,

		ErrorValue = ErrorValue,
		ErrorMessage = ErrorMessage,
		ErrorTraceback = ErrorTraceback,
	}
end

const function Success<ReturnedValueTypes...>(
	... : ReturnedValueTypes...
) : SuccessfulResult<ReturnedValueTypes...>
	const ReturnedValueCount : number =
		select("#", ...)

	const SuccessfulOperationResultStorage : SuccessfulResultStorage = {
		Succeeded = true,
		ReturnedValueCount = ReturnedValueCount,

		...
	}

	const SuccessfulOperationResult =
		setmetatable(
			SuccessfulOperationResultStorage,
			SuccessfulResultMetatable
		)

	return (SuccessfulOperationResult :: unknown)
		:: SuccessfulResult<ReturnedValueTypes...>
end

const function Failure<ErrorValueType>(
	ErrorValue : ErrorValueType,
	ErrorMessage : string?
) : FailedResult<ErrorValueType>
	const ResolvedErrorMessage =
		ErrorMessage
		or GetSafeStringRepresentation(
			ErrorValue
		)

	return CreateFailedResult(
		ErrorValue,
		ResolvedErrorMessage,
		nil
	)
end

const function FailureWithTraceback<ErrorValueType>(
	ErrorValue : ErrorValueType,
	ErrorMessage : string?
) : FailedResult<ErrorValueType>
	const ResolvedErrorMessage =
		ErrorMessage
		or GetSafeStringRepresentation(
			ErrorValue
		)

	const ErrorTraceback =
		debug.traceback(
			nil,
			2
		)

	return CreateFailedResult(
		ErrorValue,
		ResolvedErrorMessage,
		ErrorTraceback
	)
end

const function CaptureProtectedFailure(
	ErrorValue : unknown
) : MutableFailedResultStorage
	return {
		Succeeded = false,

		ErrorValue = ErrorValue,
		ErrorMessage = "",

		ErrorTraceback = debug.traceback(
			nil,
			2
		),
	}
end

const function CreateResultFromProtectedCall<ReturnedValueTypes...>(
	FailureWasCaptured : boolean,
	ProtectedCallSucceeded : boolean,
	... : unknown
) : Result<ReturnedValueTypes...>
	if ProtectedCallSucceeded then
		const ReturnedValueCount : number =
			select("#", ...)

		const SuccessfulOperationResultStorage : SuccessfulResultStorage = {
			Succeeded = true,
			ReturnedValueCount = ReturnedValueCount,

			...
		}

		const SuccessfulOperationResult =
			setmetatable(
				SuccessfulOperationResultStorage,
				SuccessfulResultMetatable
			)

		return (SuccessfulOperationResult :: unknown)
			:: SuccessfulResult<ReturnedValueTypes...>
	end

	const ProtectedFailureValue : unknown = ...

	if FailureWasCaptured then
		const CapturedFailure =
			ProtectedFailureValue
				:: MutableFailedResultStorage

		CapturedFailure.ErrorMessage =
			GetSafeStringRepresentation(
				CapturedFailure.ErrorValue
			)

		return (CapturedFailure :: unknown)
			:: FailedResult<unknown>
	end

	return CreateFailedResult(
		ProtectedFailureValue,
		GetSafeStringRepresentation(
			ProtectedFailureValue
		),
		nil
	)
end

const function Try<
	ArgumentTypes...,
	ReturnedValueTypes...
>(
	CallbackFunction : (
		ArgumentTypes...
	) -> ReturnedValueTypes...,

	... : ArgumentTypes...
) : Result<ReturnedValueTypes...>
	return CreateResultFromProtectedCall<<ReturnedValueTypes...>>(
		false,
		pcall(
			CallbackFunction,
			...
		)
	)
end

const function TryWithTraceback<
	ArgumentTypes...,
	ReturnedValueTypes...
>(
	CallbackFunction : (
		ArgumentTypes...
	) -> ReturnedValueTypes...,

	... : ArgumentTypes...
) : Result<ReturnedValueTypes...>
	return CreateResultFromProtectedCall<<ReturnedValueTypes...>>(
		true,
		xpcall(
			CallbackFunction,
			CaptureProtectedFailure,
			...
		)
	)
end

const function Freeze<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>
) : ResultWithError<
	ErrorValueType,
	ReturnedValueTypes...
>
	if not table.isfrozen(OperationResult) then
		table.freeze(OperationResult)
	end

	return OperationResult
end

const function Unwrap<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>
) : ReturnedValueTypes...
	if OperationResult.Succeeded then
		const SuccessfulOperationResult =
			OperationResult
				:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulOperationResult:GetReturnedValues()
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<ErrorValueType>

	error(
		FailedOperationResult.ErrorValue,
		0
	)
end

const function Expect<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	ExpectationMessage : string
) : ReturnedValueTypes...
	if OperationResult.Succeeded then
		const SuccessfulOperationResult =
			OperationResult
				:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulOperationResult:GetReturnedValues()
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<ErrorValueType>

	const ExpectationFailureMessage =
		ExpectationMessage
		.. ": "
		.. FailedOperationResult.ErrorMessage

	const ErrorTraceback =
		FailedOperationResult.ErrorTraceback

	if ErrorTraceback ~= nil then
		error(
			ExpectationFailureMessage
				.. "\n"
				.. ErrorTraceback,
			2
		)
	end

	error(
		ExpectationFailureMessage,
		2
	)
end

const function GetReturnedValuesOrElse<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	FallbackFunction : (
		ErrorValue : ErrorValueType,
		ErrorMessage : string,
		ErrorTraceback : string?
	) -> ReturnedValueTypes...
) : ReturnedValueTypes...
	if OperationResult.Succeeded then
		const SuccessfulOperationResult =
			OperationResult
				:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulOperationResult:GetReturnedValues()
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<ErrorValueType>

	return FallbackFunction(
		FailedOperationResult.ErrorValue,
		FailedOperationResult.ErrorMessage,
		FailedOperationResult.ErrorTraceback
	)
end

const function Flatten<
	OuterErrorValueType,
	InnerErrorValueType,
	ReturnedValueTypes...
>(
	NestedOperationResult : ResultWithError<
		OuterErrorValueType,

		ResultWithError<
			InnerErrorValueType,
			ReturnedValueTypes...
		>
	>
) : ResultWithError<
	OuterErrorValueType | InnerErrorValueType,
	ReturnedValueTypes...
>
	if not NestedOperationResult.Succeeded then
		return NestedOperationResult
			:: FailedResult<OuterErrorValueType>
	end

	const SuccessfulNestedOperationResult =
		NestedOperationResult
			:: SuccessfulResult<
				ResultWithError<
					InnerErrorValueType,
					ReturnedValueTypes...
				>
			>

	return SuccessfulNestedOperationResult:GetReturnedValues()
end

const function TransformReturnedValues<
	ErrorValueType,
	OriginalReturnedValueTypes...,
	TransformedReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		OriginalReturnedValueTypes...
	>,

	TransformationFunction : (
		OriginalReturnedValueTypes...
	) -> TransformedReturnedValueTypes...
) : ResultWithError<
	ErrorValueType,
	TransformedReturnedValueTypes...
>
	if not OperationResult.Succeeded then
		return OperationResult
			:: FailedResult<ErrorValueType>
	end

	const SuccessfulOperationResult =
		OperationResult
			:: SuccessfulResult<OriginalReturnedValueTypes...>

	return Success(
		TransformationFunction(
			SuccessfulOperationResult:GetReturnedValues()
		)
	)
end

const function ContinueWith<
	OriginalErrorValueType,
	ContinuedErrorValueType,
	OriginalReturnedValueTypes...,
	ContinuedReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		OriginalErrorValueType,
		OriginalReturnedValueTypes...
	>,

	ContinuationFunction : (
		OriginalReturnedValueTypes...
	) -> ResultWithError<
		ContinuedErrorValueType,
		ContinuedReturnedValueTypes...
	>
) : ResultWithError<
	OriginalErrorValueType | ContinuedErrorValueType,
	ContinuedReturnedValueTypes...
>
	if not OperationResult.Succeeded then
		return OperationResult
			:: FailedResult<OriginalErrorValueType>
	end

	const SuccessfulOperationResult =
		OperationResult
			:: SuccessfulResult<OriginalReturnedValueTypes...>

	return ContinuationFunction(
		SuccessfulOperationResult:GetReturnedValues()
	)
end

const function Recover<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	RecoveryFunction : (
		ErrorValue : ErrorValueType,
		ErrorMessage : string,
		ErrorTraceback : string?
	) -> ReturnedValueTypes...
) : SuccessfulResult<ReturnedValueTypes...>
	if OperationResult.Succeeded then
		return OperationResult
			:: SuccessfulResult<ReturnedValueTypes...>
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<ErrorValueType>

	return Success(
		RecoveryFunction(
			FailedOperationResult.ErrorValue,
			FailedOperationResult.ErrorMessage,
			FailedOperationResult.ErrorTraceback
		)
	)
end

const function RecoverWith<
	OriginalErrorValueType,
	RecoveredErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		OriginalErrorValueType,
		ReturnedValueTypes...
	>,

	RecoveryFunction : (
		ErrorValue : OriginalErrorValueType,
		ErrorMessage : string,
		ErrorTraceback : string?
	) -> ResultWithError<
		RecoveredErrorValueType,
		ReturnedValueTypes...
	>
) : ResultWithError<
	RecoveredErrorValueType,
	ReturnedValueTypes...
>
	if OperationResult.Succeeded then
		return OperationResult
			:: SuccessfulResult<ReturnedValueTypes...>
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<OriginalErrorValueType>

	return RecoveryFunction(
		FailedOperationResult.ErrorValue,
		FailedOperationResult.ErrorMessage,
		FailedOperationResult.ErrorTraceback
	)
end

const function TransformErrorValue<
	OriginalErrorValueType,
	TransformedErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		OriginalErrorValueType,
		ReturnedValueTypes...
	>,

	ErrorTransformationFunction : (
		ErrorValue : OriginalErrorValueType,
		ErrorMessage : string,
		ErrorTraceback : string?
	) -> TransformedErrorValueType
) : ResultWithError<
	TransformedErrorValueType,
	ReturnedValueTypes...
>
	if OperationResult.Succeeded then
		return OperationResult
			:: SuccessfulResult<ReturnedValueTypes...>
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<OriginalErrorValueType>

	const TransformedErrorValue =
		ErrorTransformationFunction(
			FailedOperationResult.ErrorValue,
			FailedOperationResult.ErrorMessage,
			FailedOperationResult.ErrorTraceback
		)

	return CreateFailedResult(
		TransformedErrorValue,
		FailedOperationResult.ErrorMessage,
		FailedOperationResult.ErrorTraceback
	)
end

const function WithErrorContext<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	ContextMessage : string
) : ResultWithError<
	ErrorValueType,
	ReturnedValueTypes...
>
	if OperationResult.Succeeded then
		return OperationResult
			:: SuccessfulResult<ReturnedValueTypes...>
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<ErrorValueType>

	return CreateFailedResult(
		FailedOperationResult.ErrorValue,

		ContextMessage
			.. ": "
			.. FailedOperationResult.ErrorMessage,

		FailedOperationResult.ErrorTraceback
	)
end

const function Inspect<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	InspectionFunction : (
		ReturnedValueTypes...
	) -> ()
) : ResultWithError<
	ErrorValueType,
	ReturnedValueTypes...
>
	if OperationResult.Succeeded then
		const SuccessfulOperationResult =
			OperationResult
				:: SuccessfulResult<ReturnedValueTypes...>

		InspectionFunction(
			SuccessfulOperationResult:GetReturnedValues()
		)
	end

	return OperationResult
end

const function InspectFailure<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	InspectionFunction : (
		ErrorValue : ErrorValueType,
		ErrorMessage : string,
		ErrorTraceback : string?
	) -> ()
) : ResultWithError<
	ErrorValueType,
	ReturnedValueTypes...
>
	if not OperationResult.Succeeded then
		const FailedOperationResult =
			OperationResult
				:: FailedResult<ErrorValueType>

		InspectionFunction(
			FailedOperationResult.ErrorValue,
			FailedOperationResult.ErrorMessage,
			FailedOperationResult.ErrorTraceback
		)
	end

	return OperationResult
end

const function Finally<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	FinalizationFunction : (
		OperationResult : ResultWithError<
			ErrorValueType,
			ReturnedValueTypes...
		>
	) -> ()
) : ResultWithError<
	ErrorValueType,
	ReturnedValueTypes...
>
	FinalizationFunction(
		OperationResult
	)

	return OperationResult
end

const function Match<
	ErrorValueType,
	ReturnedValueTypes...,
	MatchedReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>,

	SuccessfulFunction : (
		ReturnedValueTypes...
	) -> MatchedReturnedValueTypes...,

	FailedFunction : (
		ErrorValue : ErrorValueType,
		ErrorMessage : string,
		ErrorTraceback : string?
	) -> MatchedReturnedValueTypes...
) : MatchedReturnedValueTypes...
	if OperationResult.Succeeded then
		const SuccessfulOperationResult =
			OperationResult
				:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulFunction(
			SuccessfulOperationResult:GetReturnedValues()
		)
	end

	const FailedOperationResult =
		OperationResult
			:: FailedResult<ErrorValueType>

	return FailedFunction(
		FailedOperationResult.ErrorValue,
		FailedOperationResult.ErrorMessage,
		FailedOperationResult.ErrorTraceback
	)
end

const function GetSuccessfulStringRepresentation(
	... : unknown
) : string
	const ReturnedValueCount : number =
		select("#", ...)

	if ReturnedValueCount == 0 then
		return "Success()"
	end

	if ReturnedValueCount == 1 then
		const FirstReturnedValue : unknown = ...

		return
			"Success("
			.. GetSafeStringRepresentation(
				FirstReturnedValue
			)
			.. ")"
	end

	if ReturnedValueCount == 2 then
		const FirstReturnedValue, SecondReturnedValue = ...

		return
			"Success("
			.. GetSafeStringRepresentation(
				FirstReturnedValue
			)
			.. ", "
			.. GetSafeStringRepresentation(
				SecondReturnedValue
			)
			.. ")"
	end

	if ReturnedValueCount == 3 then
		const FirstReturnedValue, SecondReturnedValue, ThirdReturnedValue = ...

		return
			"Success("
			.. GetSafeStringRepresentation(
				FirstReturnedValue
			)
			.. ", "
			.. GetSafeStringRepresentation(
				SecondReturnedValue
			)
			.. ", "
			.. GetSafeStringRepresentation(
				ThirdReturnedValue
			)
			.. ")"
	end

	const StringRepresentations : { string } =
		table.create(
			ReturnedValueCount,
			""
		)

	for ReturnedValueIndex = 1, ReturnedValueCount do
		StringRepresentations[ReturnedValueIndex] =
			GetSafeStringRepresentation(
				select(
					ReturnedValueIndex,
					...
				)
			)
	end

	return
		"Success("
		.. table.concat(
			StringRepresentations,
			", "
		)
		.. ")"
end

const function GetStringRepresentation<
	ErrorValueType,
	ReturnedValueTypes...
>(
	OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
	>
) : string
	if not OperationResult.Succeeded then
		const FailedOperationResult =
			OperationResult
				:: FailedResult<ErrorValueType>

		return
			"Failure("
			.. FailedOperationResult.ErrorMessage
			.. ")"
	end

	const SuccessfulOperationResult =
		OperationResult
			:: SuccessfulResult<ReturnedValueTypes...>

	return GetSuccessfulStringRepresentation(
		SuccessfulOperationResult:GetReturnedValues()
	)
end

const Result = table.freeze({
	Success = Success,

	Failure = Failure,
	FailureWithTraceback = FailureWithTraceback,

	Try = Try,
	TryWithTraceback = TryWithTraceback,

	Freeze = Freeze,

	Unwrap = Unwrap,
	Expect = Expect,
	GetReturnedValuesOrElse = GetReturnedValuesOrElse,

	Flatten = Flatten,
	TransformReturnedValues = TransformReturnedValues,
	ContinueWith = ContinueWith,

	Recover = Recover,
	RecoverWith = RecoverWith,

	TransformErrorValue = TransformErrorValue,
	WithErrorContext = WithErrorContext,

	Inspect = Inspect,
	InspectFailure = InspectFailure,
	Finally = Finally,

	Match = Match,

	GetStringRepresentation = GetStringRepresentation,
})

return Result