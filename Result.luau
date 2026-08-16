--!strict

export type ResultStatus =
	"Success"
| "Failure"

export type SuccessfulResult<ReturnedValueTypes...> = {
	read Status : "Success",
	read GetReturnedValues : () -> ReturnedValueTypes...,
}

export type FailedResult<ErrorValueType = unknown> = {
	read Status : "Failure",

	read ErrorValue : ErrorValueType,
	read ErrorMessage : string,
	read ErrorTraceback : string,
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

type MutablePackedValues = {
	ValueCount : number,
	[number] : unknown,
}

type PackedValues = {
	read ValueCount : number,
	read [number] : unknown,
}

const function PackValues(
	... : unknown
) : PackedValues
	const PackedValueCollection : MutablePackedValues = {
		ValueCount = select("#", ...),
		...
	}

	return PackedValueCollection
end

const function UnpackReturnedValues<ReturnedValueTypes...>(
	PackedValueCollection : PackedValues,
	FirstReturnedValueIndex : number
) : ReturnedValueTypes...
	-- xpcall and pcall erase the callback's returned type pack.
	-- Keep the unavoidable unsafe bridge isolated here.
	return (table.unpack :: any)(
		PackedValueCollection,
		FirstReturnedValueIndex,
		PackedValueCollection.ValueCount
	)
end

const function GetSafeStringRepresentation(
	Value : unknown
) : string
	const StringConversionSucceeded, StringRepresentation =
		pcall(tostring, Value)

	if
		StringConversionSucceeded
		and type(StringRepresentation) == "string"
	then
		return StringRepresentation
	end

	return `<Unprintable {typeof(Value)} Value>`
end

const function NormalizeTraceback(
	ErrorTraceback : string
) : string
	if string.sub(ErrorTraceback, 1, 1) == "\n" then
		return string.sub(
			ErrorTraceback,
			2
		)
	end

	return ErrorTraceback
end

const function CreateSuccessfulResult<ReturnedValueTypes...>(
	PackedValueCollection : PackedValues,
	FirstReturnedValueIndex : number
) : SuccessfulResult<ReturnedValueTypes...>
	const function GetReturnedValues() : ReturnedValueTypes...
		return UnpackReturnedValues<<ReturnedValueTypes...>>(
			PackedValueCollection,
			FirstReturnedValueIndex
		)
	end

	const OperationResult : SuccessfulResult<ReturnedValueTypes...> = {
		Status = "Success",
		GetReturnedValues = GetReturnedValues,
	}

	table.freeze(OperationResult)

	return OperationResult
end

const function CreateFailedResult<ErrorValueType>(
	ErrorValue : ErrorValueType,
	ErrorMessage : string,
	ErrorTraceback : string
) : FailedResult<ErrorValueType>
	const OperationResult : FailedResult<ErrorValueType> = {
		Status = "Failure",

		ErrorValue = ErrorValue,
		ErrorMessage = ErrorMessage,
		ErrorTraceback = ErrorTraceback,
	}

	table.freeze(OperationResult)

	return OperationResult
end

const function Success<ReturnedValueTypes...>(
	... : ReturnedValueTypes...
) : SuccessfulResult<ReturnedValueTypes...>
	return CreateSuccessfulResult<<ReturnedValueTypes...>>(
		PackValues(...),
		1
	)
end

const function Failure<ErrorValueType>(
	ErrorValue : ErrorValueType,
	ErrorMessage : string?
) : FailedResult<ErrorValueType>
	const ResolvedErrorMessage =
		if ErrorMessage ~= nil then
		ErrorMessage
		else
		GetSafeStringRepresentation(
			ErrorValue
		)

	const ErrorTraceback =
		NormalizeTraceback(
			debug.traceback(
				"",
				2
			)
		)

	return CreateFailedResult(
		ErrorValue,
		ResolvedErrorMessage,
		ErrorTraceback
	)
end

const function CaptureProtectedFailure(
	ErrorValue : unknown
) : FailedResult<unknown>
	const ErrorMessage =
		if type(ErrorValue) == "string" then
		ErrorValue
		else
		`<{typeof(ErrorValue)} Error>`

	const ErrorTraceback =
		NormalizeTraceback(
			debug.traceback(
				"",
				2
			)
		)

	return CreateFailedResult(
		ErrorValue,
		ErrorMessage,
		ErrorTraceback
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
	const PackedProtectedCallValues =
		PackValues(
			xpcall(
				CallbackFunction,
				CaptureProtectedFailure,
				...
			)
		)

	const ProtectedCallSucceeded =
		PackedProtectedCallValues[1]

	if ProtectedCallSucceeded == true then
		return CreateSuccessfulResult<<ReturnedValueTypes...>>(
			PackedProtectedCallValues,
			2
		)
	end

	const ProtectedFailure =
		PackedProtectedCallValues[2]

	return ProtectedFailure
	:: FailedResult<unknown>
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
	if OperationResult.Status == "Success" then
		const SuccessfulOperationResult =
			OperationResult
		:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulOperationResult.GetReturnedValues()
	end

	const FailedOperationResult =
		OperationResult
	:: FailedResult<ErrorValueType>

	error(
		FailedOperationResult.ErrorValue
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
	if OperationResult.Status == "Success" then
		const SuccessfulOperationResult =
			OperationResult
		:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulOperationResult.GetReturnedValues()
	end

	const FailedOperationResult =
		OperationResult
	:: FailedResult<ErrorValueType>

	error(
		`{ExpectationMessage}: {FailedOperationResult.ErrorMessage}\n{FailedOperationResult.ErrorTraceback}`,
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
			ErrorTraceback : string
		) -> ReturnedValueTypes...
	) : ReturnedValueTypes...
	if OperationResult.Status == "Success" then
		const SuccessfulOperationResult =
			OperationResult
		:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulOperationResult.GetReturnedValues()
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
	if NestedOperationResult.Status == "Failure" then
		const FailedNestedOperationResult =
			NestedOperationResult
		:: FailedResult<OuterErrorValueType>

		return FailedNestedOperationResult
	end

	const SuccessfulNestedOperationResult =
		NestedOperationResult
	:: SuccessfulResult<
		ResultWithError<
		InnerErrorValueType,
		ReturnedValueTypes...
		>
		>

	return SuccessfulNestedOperationResult.GetReturnedValues()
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
	if OperationResult.Status == "Failure" then
		const FailedOperationResult =
			OperationResult
		:: FailedResult<ErrorValueType>

		return FailedOperationResult
	end

	const SuccessfulOperationResult =
		OperationResult
	:: SuccessfulResult<OriginalReturnedValueTypes...>

	return Success(
		TransformationFunction(
			SuccessfulOperationResult.GetReturnedValues()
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
	if OperationResult.Status == "Failure" then
		const FailedOperationResult =
			OperationResult
		:: FailedResult<OriginalErrorValueType>

		return FailedOperationResult
	end

	const SuccessfulOperationResult =
		OperationResult
	:: SuccessfulResult<OriginalReturnedValueTypes...>

	return ContinuationFunction(
		SuccessfulOperationResult.GetReturnedValues()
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
			ErrorTraceback : string
		) -> ReturnedValueTypes...
	) : SuccessfulResult<ReturnedValueTypes...>
	if OperationResult.Status == "Success" then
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
			ErrorTraceback : string
		) -> ResultWithError<
		RecoveredErrorValueType,
		ReturnedValueTypes...
		>
	) : ResultWithError<
	RecoveredErrorValueType,
	ReturnedValueTypes...
	>
	if OperationResult.Status == "Success" then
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

		ErrorValueTransformationFunction : (
			ErrorValue : OriginalErrorValueType,
			ErrorMessage : string,
			ErrorTraceback : string
		) -> TransformedErrorValueType
	) : ResultWithError<
	TransformedErrorValueType,
	ReturnedValueTypes...
	>
	if OperationResult.Status == "Success" then
		return OperationResult
		:: SuccessfulResult<ReturnedValueTypes...>
	end

	const FailedOperationResult =
		OperationResult
	:: FailedResult<OriginalErrorValueType>

	const TransformedErrorValue =
		ErrorValueTransformationFunction(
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
	if OperationResult.Status == "Success" then
		return OperationResult
		:: SuccessfulResult<ReturnedValueTypes...>
	end

	const FailedOperationResult =
		OperationResult
	:: FailedResult<ErrorValueType>

	return CreateFailedResult(
		FailedOperationResult.ErrorValue,
		`{ContextMessage}: {FailedOperationResult.ErrorMessage}`,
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
	if OperationResult.Status == "Success" then
		const SuccessfulOperationResult =
			OperationResult
		:: SuccessfulResult<ReturnedValueTypes...>

		InspectionFunction(
			SuccessfulOperationResult.GetReturnedValues()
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
			ErrorTraceback : string
		) -> ()
	) : ResultWithError<
	ErrorValueType,
	ReturnedValueTypes...
	>
	if OperationResult.Status == "Failure" then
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
			ErrorTraceback : string
		) -> MatchedReturnedValueTypes...
	) : MatchedReturnedValueTypes...
	if OperationResult.Status == "Success" then
		const SuccessfulOperationResult =
			OperationResult
		:: SuccessfulResult<ReturnedValueTypes...>

		return SuccessfulFunction(
			SuccessfulOperationResult.GetReturnedValues()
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

const function GetStringRepresentation<
	ErrorValueType,
	ReturnedValueTypes...
	>(
		OperationResult : ResultWithError<
		ErrorValueType,
		ReturnedValueTypes...
		>
	) : string
	if OperationResult.Status == "Failure" then
		const FailedOperationResult =
			OperationResult
		:: FailedResult<ErrorValueType>

		return `Failure({FailedOperationResult.ErrorMessage})`
	end

	const SuccessfulOperationResult =
		OperationResult
	:: SuccessfulResult<ReturnedValueTypes...>

	const PackedReturnedValues =
		PackValues(
			SuccessfulOperationResult.GetReturnedValues()
		)

	const StringRepresentations : { string } =
		table.create(
			PackedReturnedValues.ValueCount,
			""
		)

	for ReturnedValueIndex = 1, PackedReturnedValues.ValueCount do
		StringRepresentations[ReturnedValueIndex] =
			GetSafeStringRepresentation(
				PackedReturnedValues[
				ReturnedValueIndex
				]
			)
	end

	return `Success({table.concat(StringRepresentations, ", ")})`
end

type ResultLibrary = {
	read Success : typeof(Success),
	read Failure : typeof(Failure),
	read Try : typeof(Try),

	read Unwrap : typeof(Unwrap),
	read Expect : typeof(Expect),
	read GetReturnedValuesOrElse : typeof(GetReturnedValuesOrElse),

	read Flatten : typeof(Flatten),
	read TransformReturnedValues : typeof(TransformReturnedValues),
	read ContinueWith : typeof(ContinueWith),

	read Recover : typeof(Recover),
	read RecoverWith : typeof(RecoverWith),

	read TransformErrorValue : typeof(TransformErrorValue),
	read WithErrorContext : typeof(WithErrorContext),

	read Inspect : typeof(Inspect),
	read InspectFailure : typeof(InspectFailure),
	read Finally : typeof(Finally),

	read Match : typeof(Match),
	read GetStringRepresentation : typeof(GetStringRepresentation),
}

const Result : ResultLibrary = {
	Success = Success,
	Failure = Failure,
	Try = Try,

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
}

table.freeze(Result)

return Result